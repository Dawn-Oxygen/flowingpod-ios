import 'package:background_downloader/background_downloader.dart' as bg;

/// Raised when a native background download cannot finish; [message] is user
/// facing.
class BackgroundDownloadException implements Exception {
  const BackgroundDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Native background download surface used on iOS (URLSession).
///
/// Kept behind an interface so tests can exercise [DownloadService] without
/// touching platform channels.
abstract class BackgroundDownloadClient {
  /// Initialises the native downloader and resumes tasks from a previous run.
  Future<void> start();

  /// Downloads [url] as [filename] inside [directory] below the app documents
  /// folder and returns the absolute path of the saved file.
  Future<String> download({
    required String taskId,
    required String url,
    required String filename,
    required String directory,
    required Map<String, String> headers,
    required String metaData,
    void Function(double progress)? onProgress,
  });
}

/// iOS implementation backed by `URLSession` through `background_downloader`.
class IosBackgroundDownloadClient implements BackgroundDownloadClient {
  const IosBackgroundDownloadClient();

  @override
  Future<void> start() => bg.FileDownloader().start(autoCleanDatabase: true);

  @override
  Future<String> download({
    required String taskId,
    required String url,
    required String filename,
    required String directory,
    required Map<String, String> headers,
    required String metaData,
    void Function(double progress)? onProgress,
  }) async {
    final downloader = bg.FileDownloader();
    final task = bg.DownloadTask(
      taskId: taskId,
      url: url,
      filename: filename,
      directory: directory,
      baseDirectory: bg.BaseDirectory.applicationDocuments,
      headers: headers,
      allowPause: true,
      retries: 2,
      updates: bg.Updates.statusAndProgress,
      metaData: metaData,
    );
    final result = await downloader.download(
      task,
      onProgress: (progress) {
        if (progress >= 0 && progress <= 1) onProgress?.call(progress);
      },
    );
    switch (result.status) {
      case bg.TaskStatus.complete:
        return task.filePath();
      case bg.TaskStatus.notFound:
        throw const BackgroundDownloadException('下载失败：资源不存在或已失效');
      case bg.TaskStatus.canceled:
        throw const BackgroundDownloadException('下载已取消');
      default:
        throw const BackgroundDownloadException('下载失败：网络中断或服务器无响应');
    }
  }
}

/// Starts background download tracking on iOS, ignoring initialisation errors.
Future<void> startIosBackgroundDownloads() async {
  try {
    await const IosBackgroundDownloadClient().start();
  } catch (_) {
    // Downloads still work in the foreground through the same native client.
  }
}
