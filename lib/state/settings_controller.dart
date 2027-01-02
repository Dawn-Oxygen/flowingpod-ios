import 'package:wmusic/core/models/app_theme_mode.dart';
import 'package:wmusic/core/models/netease_quality.dart';
import 'package:wmusic/core/models/theme_seed.dart';
import 'package:wmusic/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether tapping a track opens the full screen player automatically.
final NotifierProvider<AutoOpenPlayerController, bool> autoOpenPlayerProvider =
    NotifierProvider<AutoOpenPlayerController, bool>(
      AutoOpenPlayerController.new,
    );

class AutoOpenPlayerController extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).loadAutoOpenPlayer();

  Future<void> setEnabled(bool value) async {
    await ref.read(settingsRepositoryProvider).setAutoOpenPlayer(value);
    if (ref.mounted) state = value;
  }
}

/// Brightness preference chosen in 设置, applied to the whole app.
final NotifierProvider<ThemeModeController, AppThemeMode> themeModeProvider =
    NotifierProvider<ThemeModeController, AppThemeMode>(
      ThemeModeController.new,
    );

class ThemeModeController extends Notifier<AppThemeMode> {
  @override
  AppThemeMode build() => ref.watch(settingsRepositoryProvider).loadThemeMode();

  Future<void> setMode(AppThemeMode mode) async {
    await ref.read(settingsRepositoryProvider).setThemeMode(mode);
    if (ref.mounted) state = mode;
  }
}

/// Whether the theme follows the system wallpaper/accent colour.
final NotifierProvider<DynamicColorController, bool> dynamicColorProvider =
    NotifierProvider<DynamicColorController, bool>(DynamicColorController.new);

class DynamicColorController extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).loadDynamicColor();

  Future<void> setEnabled(bool value) async {
    await ref.read(settingsRepositoryProvider).setDynamicColor(value);
    if (ref.mounted) state = value;
  }
}

/// Brand seed colour used by the theme when dynamic colour is off.
final NotifierProvider<ThemeSeedController, ThemeSeed> themeSeedProvider =
    NotifierProvider<ThemeSeedController, ThemeSeed>(ThemeSeedController.new);

class ThemeSeedController extends Notifier<ThemeSeed> {
  @override
  ThemeSeed build() => ref.watch(settingsRepositoryProvider).loadThemeSeed();

  Future<void> setSeed(ThemeSeed seed) async {
    await ref.read(settingsRepositoryProvider).setThemeSeed(seed);
    if (ref.mounted) state = seed;
  }
}

/// Whether playback evens out the loudness of different tracks.
final NotifierProvider<VolumeLevelingController, bool> volumeLevelingProvider =
    NotifierProvider<VolumeLevelingController, bool>(
      VolumeLevelingController.new,
    );

class VolumeLevelingController extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).loadVolumeLeveling();

  Future<void> setEnabled(bool value) async {
    await ref.read(settingsRepositoryProvider).setVolumeLeveling(value);
    if (!ref.mounted) return;
    state = value;
    await ref.read(audioEffectsProvider).setVolumeLevelingEnabled(value);
  }
}

/// Folder downloads are saved to; `null` keeps the default Music folder.
final NotifierProvider<DownloadDirectoryController, String?>
downloadDirectoryProvider =
    NotifierProvider<DownloadDirectoryController, String?>(
      DownloadDirectoryController.new,
    );

class DownloadDirectoryController extends Notifier<String?> {
  @override
  String? build() =>
      ref.watch(settingsRepositoryProvider).loadDownloadDirectory();

  Future<void> setDirectory(String? path) async {
    await ref.read(settingsRepositoryProvider).setDownloadDirectory(path);
    if (ref.mounted) state = path;
  }
}

/// Remembered sound quality for NetEase songs, applied when a stream is
/// resolved and shown in the player's quality menu.
final NotifierProvider<NeteaseQualityController, NeteaseQuality>
neteaseQualityProvider =
    NotifierProvider<NeteaseQualityController, NeteaseQuality>(
      NeteaseQualityController.new,
    );

class NeteaseQualityController extends Notifier<NeteaseQuality> {
  @override
  NeteaseQuality build() =>
      ref.watch(settingsRepositoryProvider).loadNeteaseQuality();

  Future<void> setQuality(NeteaseQuality quality) async {
    await ref.read(settingsRepositoryProvider).setNeteaseQuality(quality);
    if (ref.mounted) state = quality;
  }
}

/// Remembered sound quality used by downloads (批量下载与下载音质面板默认值).
final NotifierProvider<DownloadQualityController, NeteaseQuality>
downloadQualityProvider =
    NotifierProvider<DownloadQualityController, NeteaseQuality>(
      DownloadQualityController.new,
    );

class DownloadQualityController extends Notifier<NeteaseQuality> {
  @override
  NeteaseQuality build() =>
      ref.watch(settingsRepositoryProvider).loadDownloadQuality();

  Future<void> setQuality(NeteaseQuality quality) async {
    await ref.read(settingsRepositoryProvider).setDownloadQuality(quality);
    if (ref.mounted) state = quality;
  }
}

/// Whether submitted search keywords are stored on the device.
final NotifierProvider<RecordSearchHistoryController, bool>
recordSearchHistoryProvider =
    NotifierProvider<RecordSearchHistoryController, bool>(
      RecordSearchHistoryController.new,
    );

class RecordSearchHistoryController extends Notifier<bool> {
  @override
  bool build() =>
      ref.watch(settingsRepositoryProvider).loadRecordSearchHistory();

  Future<void> setEnabled(bool value) async {
    await ref.read(settingsRepositoryProvider).setRecordSearchHistory(value);
    if (ref.mounted) state = value;
  }
}

/// Whether played tracks are stored on the device.
final NotifierProvider<RecordPlayHistoryController, bool>
recordPlayHistoryProvider = NotifierProvider<RecordPlayHistoryController, bool>(
  RecordPlayHistoryController.new,
);

class RecordPlayHistoryController extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).loadRecordPlayHistory();

  Future<void> setEnabled(bool value) async {
    await ref.read(settingsRepositoryProvider).setRecordPlayHistory(value);
    if (ref.mounted) state = value;
  }
}

/// Whether NetEase search requests carry the login session.
final NotifierProvider<NeteaseSearchAccountController, bool>
neteaseSearchAccountProvider =
    NotifierProvider<NeteaseSearchAccountController, bool>(
      NeteaseSearchAccountController.new,
    );

class NeteaseSearchAccountController extends Notifier<bool> {
  @override
  bool build() =>
      ref.watch(settingsRepositoryProvider).loadNeteaseSearchAccount();

  Future<void> setEnabled(bool value) async {
    await ref.read(settingsRepositoryProvider).setNeteaseSearchAccount(value);
    if (ref.mounted) state = value;
  }
}

/// Whether NetEase stream resolution carries the login session.
final NotifierProvider<NeteasePlaybackAccountController, bool>
neteasePlaybackAccountProvider =
    NotifierProvider<NeteasePlaybackAccountController, bool>(
      NeteasePlaybackAccountController.new,
    );

class NeteasePlaybackAccountController extends Notifier<bool> {
  @override
  bool build() =>
      ref.watch(settingsRepositoryProvider).loadNeteasePlaybackAccount();

  Future<void> setEnabled(bool value) async {
    await ref.read(settingsRepositoryProvider).setNeteasePlaybackAccount(value);
    if (ref.mounted) state = value;
  }
}
