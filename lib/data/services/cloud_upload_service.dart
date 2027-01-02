import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/api/netease_endpoints.dart';
import 'package:flowingpod/core/models/json_utils.dart';
import 'package:flowingpod/core/utils/local_media.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';

/// 云盘上传失败；[message] 面向用户。
class CloudUploadException implements Exception {
  const CloudUploadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 从文件名推断的云盘歌曲元数据。
typedef CloudTrackMetadata = ({String title, String artist, String album});

/// 解析「歌手 - 歌名.ext」形式的文件名；缺少分隔符时整段作为歌名。
CloudTrackMetadata parseCloudTrackMetadata(String filename) {
  final dot = filename.lastIndexOf('.');
  final stem = dot > 0 ? filename.substring(0, dot) : filename;
  final parts = stem.split(' - ');
  final title = (parts.length > 1 ? parts.sublist(1).join(' - ') : stem)
      .trim();
  final artist = (parts.length > 1 ? parts.first : '').trim();
  return (
    title: title.isEmpty ? '未知歌曲' : title,
    artist: artist.isEmpty ? '未知歌手' : artist,
    album: '未知专辑',
  );
}

/// 一个待上传到云盘的本地音频文件。
class PickedCloudFile {
  const PickedCloudFile({required this.name, required this.readBytes});

  final String name;
  final Future<Uint8List> Function() readBytes;
}

/// 打开文件选择器挑选要上传到云盘的音频；取消返回 `null`。
Future<PickedCloudFile?> pickAudioFileForCloudUpload() async {
  final picked = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: LocalMedia.extensions.toList()..sort(),
  );
  if (picked.isEmpty) return null;
  final first = picked.first;
  return PickedCloudFile(name: first.name, readBytes: first.readAsBytes);
}

/// 把音频字节上传到 NOS 对象存储；抽成接口便于测试替换。
abstract interface class CloudUploadTransport {
  Future<void> upload({
    required String url,
    required Map<String, String> headers,
    required Uint8List bytes,
    void Function(int sent, int total)? onSendProgress,
  });
}

/// 默认实现：用 Dio 把文件 POST 到网易云 NOS 上传入口。
class DioCloudUploadTransport implements CloudUploadTransport {
  DioCloudUploadTransport({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(minutes: 5),
              receiveTimeout: const Duration(minutes: 5),
              validateStatus: (_) => true,
            ),
          );

  final Dio _dio;

  @override
  Future<void> upload({
    required String url,
    required Map<String, String> headers,
    required Uint8List bytes,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    final contentType = headers['Content-Type'] ?? 'application/octet-stream';
    final rest = Map<String, String>.from(headers)..remove('Content-Type');
    final response = await _dio.post<dynamic>(
      url,
      data: bytes,
      options: Options(
        headers: rest,
        contentType: contentType,
        validateStatus: (_) => true,
      ),
      onSendProgress: onSendProgress,
    );
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw CloudUploadException('上传文件失败（$status）');
    }
    final body = response.data;
    if (body is Map) {
      final code = body['code'];
      if (code != null && JsonUtils.integer(code, fallback: 200) != 200) {
        throw CloudUploadException(
          JsonUtils.string(
            body['message'] ?? body['msg'],
            fallback: '上传文件失败（$code）',
          ),
        );
      }
    }
  }
}

/// 网易云盘上传：检查 → 分配令牌 → 上传 NOS → 提交信息 → 发布。
class CloudUploadService {
  CloudUploadService(this._repository, {CloudUploadTransport? transport})
    : _transport = transport ?? DioCloudUploadTransport();

  final NeteaseRepository _repository;
  final CloudUploadTransport _transport;

  /// 上传 [bytes] 并返回新云盘歌曲 id；[onProgress] 报告 0..1 进度。
  Future<int> uploadBytes({
    required String filename,
    required Uint8List bytes,
    String? title,
    String? artist,
    String? album,
    void Function(double progress)? onProgress,
  }) async {
    final dot = filename.lastIndexOf('.');
    final ext = dot > 0 ? filename.substring(dot + 1).toLowerCase() : 'mp3';
    final md5 = crypto.md5.convert(bytes).toString();
    try {
      onProgress?.call(0);
      final check = await _repository.checkCloudUpload(
        md5: md5,
        length: bytes.length,
        ext: ext,
      );
      final token = await _repository.allocCloudUploadToken(
        filename: filename,
        md5: md5,
        ext: ext,
      );
      if (check.needUpload) {
        final bucket = token.bucket.isEmpty
            ? NeteaseEndpoints.cloudBucket
            : token.bucket;
        final objectKey = token.objectKey.replaceAll('/', '%2F');
        final url =
            '${NeteaseEndpoints.cloudNosUploadHost}/$bucket/$objectKey'
            '?version=1.0&offset=0&complete=true';
        await _transport.upload(
          url: url,
          headers: {
            'x-nos-token': token.token,
            'Content-MD5': md5,
            'Content-Type': _contentTypeFor(ext),
          },
          bytes: bytes,
          onSendProgress: (sent, total) {
            if (total > 0) {
              onProgress?.call((sent / total).clamp(0.0, 1.0));
            }
          },
        );
      }
      onProgress?.call(1);
      final meta = parseCloudTrackMetadata(filename);
      final createdId = await _repository.submitCloudUploadInfo(
        resourceId: token.resourceId,
        songId: '${check.songId}',
        md5: md5,
        filename: filename,
        title: title ?? meta.title,
        artist: artist ?? meta.artist,
        album: album ?? meta.album,
      );
      final songId = createdId > 0 ? createdId : check.songId;
      if (songId > 0) await _repository.publishCloudSong(songId);
      return songId;
    } on ApiException catch (error) {
      throw CloudUploadException(error.message);
    } on CloudUploadException {
      rethrow;
    } on DioException {
      throw const CloudUploadException('上传失败：网络中断或服务器无响应');
    } catch (_) {
      throw const CloudUploadException('上传失败，请稍后重试');
    }
  }

  String _contentTypeFor(String ext) => switch (ext) {
    'mp3' => 'audio/mpeg',
    'flac' => 'audio/flac',
    'm4a' => 'audio/mp4',
    'aac' => 'audio/aac',
    'wav' => 'audio/wav',
    'ogg' => 'audio/ogg',
    _ => 'application/octet-stream',
  };
}
