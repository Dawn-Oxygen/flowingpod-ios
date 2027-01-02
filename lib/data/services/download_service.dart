import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_quality.dart';
import 'package:flowingpod/core/utils/local_media.dart';
import 'package:flowingpod/core/utils/storage_paths.dart';
import 'package:flowingpod/data/repositories/local_downloads_repository.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/data/services/background_download.dart';
import 'package:flowingpod/data/services/download_bridge.dart';

/// Raised when a track cannot be downloaded; [message] is user facing.
class DownloadException implements Exception {
  const DownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Where the finished download was written and at which served quality.
class QueuedDownload {
  const QueuedDownload({required this.file, required this.qualityLabel});

  final File file;
  final String qualityLabel;
}

/// Progress event of an in-app (non-Android bridge) download.
class DownloadProgress {
  const DownloadProgress({
    required this.track,
    required this.received,
    required this.total,
    this.done = false,
    this.error,
  });

  final MediaTrack track;
  final int received;
  final int total;
  final bool done;
  final String? error;

  double? get fraction =>
      total > 0 ? (received / total).clamp(0.0, 1.0) : null;
}

/// Resolves a playable stream and downloads it to local storage.
///
/// Android hands the transfer to the native foreground service (progress in a
/// system notification). iOS runs through `URLSession` so downloads keep going
/// while the app is in the background, and other platforms stream the file
/// directly into place with Dio, both reporting progress through
/// [progressStream].
class DownloadService {
  DownloadService(
    this._neteaseRepository, {
    Dio? dio,
    bool? directDownload,
    BackgroundDownloadClient? backgroundDownloader,
    LocalDownloadsRepository? downloads,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(minutes: 5),
              ),
            ),
        // ignore: prefer_initializing_formals
        _directDownload = directDownload,
        // ignore: prefer_initializing_formals
        _backgroundDownloader = backgroundDownloader,
        // ignore: prefer_initializing_formals
        _downloads = downloads;

  static const Map<String, String> _neteaseHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
    'Referer': 'https://music.163.com/',
  };

  static const Set<String> _knownExtensions = LocalMedia.extensions;

  final NeteaseRepository _neteaseRepository;
  final Dio _dio;
  final bool? _directDownload;
  final BackgroundDownloadClient? _backgroundDownloader;
  final LocalDownloadsRepository? _downloads;
  final StreamController<DownloadProgress> _progressController =
      StreamController<DownloadProgress>.broadcast();
  final Map<String, DownloadProgress> _active = {};

  Stream<DownloadProgress> get progressStream => _progressController.stream;

  /// In-flight direct downloads keyed by `track.id`.
  Map<String, DownloadProgress> get activeDownloads => Map.unmodifiable(_active);

  bool get _useDirectDownload =>
      _directDownload ?? (!Platform.isAndroid && !Platform.isIOS);

  bool get _useBackgroundDownload =>
      _backgroundDownloader != null || (_directDownload == null && Platform.isIOS);

  void dispose() {
    _progressController.close();
  }

  /// Resolves [track] and downloads it into [directory], defaulting to
  /// the Music folder. Uses [quality], or 极高 when not specified.
  Future<QueuedDownload> enqueue(
    MediaTrack track, {
    NeteaseQuality? quality,
    String? directory,
  }) async {
    final _ResolvedDownload resolved;
    try {
      resolved = await _resolve(track, quality);
    } on ApiException catch (error) {
      throw DownloadException(error.message);
    }

    final useBackground = _useBackgroundDownload;
    // iOS background URLSession tasks always land in Documents/Music, so a
    // stale custom folder preference cannot be honoured there.
    final folder = Directory(
      useBackground && _backgroundDownloader == null
          ? StoragePaths.defaultMusicDirectory
          : (directory == null || directory.trim().isEmpty)
          ? StoragePaths.defaultMusicDirectory
          : directory,
    );
    try {
      await folder.create(recursive: true);
    } on FileSystemException {
      throw const DownloadException('无法创建下载文件夹，请检查存储权限或修改下载路径');
    }

    final file = await _availableFile(folder, track, resolved.extension);
    if (useBackground) {
      await _downloadInBackground(track, resolved, file);
    } else if (_useDirectDownload) {
      await _downloadDirect(track, resolved, file);
    } else {
      final started = await DownloadBridge.enqueueDownload(
        urls: [resolved.url],
        headers: resolved.headers,
        filePath: file.path,
        title: track.title,
        subtitle: [track.artist, resolved.qualityLabel]
            .where((part) => part.trim().isNotEmpty)
            .join(' · '),
      );
      if (!started) {
        throw const DownloadException('无法启动后台下载，请稍后重试');
      }
    }
    await _downloads?.record(track);
    return QueuedDownload(file: file, qualityLabel: resolved.qualityLabel);
  }

  Future<void> _downloadInBackground(
    MediaTrack track,
    _ResolvedDownload resolved,
    File target,
  ) async {
    final client = _backgroundDownloader ?? const IosBackgroundDownloadClient();
    final filename = target.path.split(Platform.pathSeparator).last;
    var latest = DownloadProgress(track: track, received: 0, total: 1000);
    _active[track.id] = latest;
    if (!_progressController.isClosed) _progressController.add(latest);
    try {
      await client.download(
        taskId: 'track-${track.songId}-${DateTime.now().millisecondsSinceEpoch}',
        url: resolved.url,
        filename: filename,
        directory: 'Music',
        headers: resolved.headers,
        metaData: jsonEncode(track.toJson()),
        onProgress: (progress) {
          final fraction = progress.clamp(0.0, 1.0);
          latest = DownloadProgress(
            track: track,
            received: (fraction * 1000).round(),
            total: 1000,
          );
          _active[track.id] = latest;
          if (!_progressController.isClosed) _progressController.add(latest);
        },
      );
      final done = DownloadProgress(
        track: track,
        received: 1000,
        total: 1000,
        done: true,
      );
      _active.remove(track.id);
      if (!_progressController.isClosed) _progressController.add(done);
    } on BackgroundDownloadException catch (error) {
      _active.remove(track.id);
      final failed = DownloadProgress(
        track: track,
        received: latest.received,
        total: latest.total,
        error: error.message,
      );
      if (!_progressController.isClosed) _progressController.add(failed);
      throw DownloadException(error.message);
    } catch (_) {
      _active.remove(track.id);
      const message = '下载失败：网络中断或服务器无响应';
      final failed = DownloadProgress(
        track: track,
        received: latest.received,
        total: latest.total,
        error: message,
      );
      if (!_progressController.isClosed) _progressController.add(failed);
      throw const DownloadException(message);
    }
  }

  Future<void> _downloadDirect(
    MediaTrack track,
    _ResolvedDownload resolved,
    File target,
  ) async {
    final part = File('${target.path}.part');
    var latest = DownloadProgress(track: track, received: 0, total: 0);
    _active[track.id] = latest;
    _progressController.add(latest);
    try {
      await _dio.download(
        resolved.url,
        part.path,
        options: Options(
          headers: resolved.headers,
          responseType: ResponseType.stream,
        ),
        onReceiveProgress: (received, total) {
          latest = DownloadProgress(
            track: track,
            received: received,
            total: total,
          );
          _active[track.id] = latest;
          if (!_progressController.isClosed) _progressController.add(latest);
        },
      );
      if (await target.exists()) await target.delete();
      await part.rename(target.path);
      final done = DownloadProgress(
        track: track,
        received: latest.received,
        total: latest.total,
        done: true,
      );
      _active.remove(track.id);
      if (!_progressController.isClosed) _progressController.add(done);
    } on DioException catch (error) {
      await _cleanupPart(part);
      _active.remove(track.id);
      final message = switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout => '下载超时，请检查网络后重试',
        _ => '下载失败：网络中断或服务器无响应',
      };
      final failed = DownloadProgress(
        track: track,
        received: latest.received,
        total: latest.total,
        error: message,
      );
      if (!_progressController.isClosed) _progressController.add(failed);
      throw DownloadException(message);
    } catch (error) {
      await _cleanupPart(part);
      _active.remove(track.id);
      const message = '保存文件失败，请检查存储空间';
      final failed = DownloadProgress(
        track: track,
        received: latest.received,
        total: latest.total,
        error: message,
      );
      if (!_progressController.isClosed) _progressController.add(failed);
      throw const DownloadException(message);
    }
  }

  Future<void> _cleanupPart(File part) async {
    try {
      if (await part.exists()) await part.delete();
    } catch (_) {
      // Best-effort cleanup of partial download files.
    }
  }

  Future<_ResolvedDownload> _resolve(
    MediaTrack track,
    NeteaseQuality? quality,
  ) async {
    if (track.songId <= 0) {
      throw const DownloadException('无法识别该网易云歌曲');
    }
    final requested = quality ?? NeteaseQuality.exhigh;
    final result = await _neteaseRepository.fetchSongUrl(
      track.songId,
      quality: requested,
    );
    if (result == null) {
      throw const DownloadException('无法获取下载链接，该歌曲可能受版权限制或需要登录');
    }
    final served = result.level ?? requested;
    return _ResolvedDownload(
      url: result.url,
      headers: _neteaseHeaders,
      qualityLabel: served.label,
      extension: _extensionFromUrl(
        result.url,
        fallback: served.index >= NeteaseQuality.lossless.index
            ? 'flac'
            : 'mp3',
      ),
    );
  }

  String _extensionFromUrl(String url, {required String fallback}) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    final dot = path.lastIndexOf('.');
    if (dot < 0) return fallback;
    final extension = path.substring(dot + 1);
    return _knownExtensions.contains(extension) ? extension : fallback;
  }

  Future<File> _availableFile(
    Directory folder,
    MediaTrack track,
    String extension,
  ) async {
    final stem = LocalMedia.fileStem(track);
    var candidate = File(
      '${folder.path}${Platform.pathSeparator}$stem.$extension',
    );
    var index = 1;
    while (await candidate.exists()) {
      candidate = File(
        '${folder.path}${Platform.pathSeparator}$stem ($index).$extension',
      );
      index++;
    }
    return candidate;
  }
}

class _ResolvedDownload {
  const _ResolvedDownload({
    required this.url,
    required this.headers,
    required this.qualityLabel,
    required this.extension,
  });

  final String url;
  final Map<String, String> headers;
  final String qualityLabel;
  final String extension;
}
