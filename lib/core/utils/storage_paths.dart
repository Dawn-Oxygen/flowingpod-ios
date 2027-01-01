import 'dart:io';

/// Filesystem locations used by the app.
abstract final class StoragePaths {
  /// Shared Music folder on Android's primary storage.
  static const String androidMusicDirectory = '/storage/emulated/0/Music';

  /// Folder resolved via `path_provider` in `main()` on platforms without a
  /// shared Music folder: Documents/Music on iOS (visible in the Files app) and
  /// Application Support/Music on desktop platforms.
  static String? fallbackMusicDirectory;

  /// Where downloads go until the user picks another folder.
  static String get defaultMusicDirectory => Platform.isAndroid
      ? androidMusicDirectory
      : (fallbackMusicDirectory ??
            '${Directory.current.path}${Platform.pathSeparator}Music');
}
