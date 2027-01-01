import 'dart:io';

/// Filesystem locations used by the app.
abstract final class StoragePaths {
  /// Shared Music folder on Android's primary storage.
  static const String androidMusicDirectory = '/storage/emulated/0/Music';

  /// App-support Music folder resolved via `path_provider` in `main()` on
  /// platforms without a shared Music folder (such as iOS).
  static String? fallbackMusicDirectory;

  /// Where downloads go until the user picks another folder.
  static String get defaultMusicDirectory => Platform.isAndroid
      ? androidMusicDirectory
      : (fallbackMusicDirectory ??
            '${Directory.current.path}${Platform.pathSeparator}Music');
}
