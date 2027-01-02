import 'dart:convert';

import 'package:wmusic/core/models/app_theme_mode.dart';
import 'package:wmusic/core/models/audio_effect_settings.dart';
import 'package:wmusic/core/models/json_utils.dart';
import 'package:wmusic/core/models/netease_quality.dart';
import 'package:wmusic/core/models/theme_seed.dart';
import 'package:wmusic/core/models/update_check_frequency.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App preferences stored on this device.
class SettingsRepository {
  SettingsRepository(this._prefs);

  static const String _autoOpenPlayerKey = 'settings_auto_open_player_v1';
  static const String _themeModeKey = 'settings_theme_mode_v1';
  static const String _dynamicColorKey = 'settings_dynamic_color_v1';
  static const String _audioEffectsKey = 'settings_audio_effects_v1';

  /// Read by the audio service at startup, before the settings UI exists.
  static const String volumeLevelingKey = 'settings_volume_leveling_v1';

  static const String _downloadDirectoryKey = 'settings_download_directory_v1';
  static const String _downloadQualityKey = 'settings_download_quality_v1';

  static const String _updateFrequencyKey = 'settings_update_frequency_v1';
  static const String _lastUpdateCheckKey = 'settings_last_update_check_v1';

  static const String audioCacheLimitKey = 'settings_audio_cache_limit_mb_v1';

  static const String _recordSearchHistoryKey =
      'settings_privacy_record_search_history_v1';
  static const String _recordPlayHistoryKey =
      'settings_privacy_record_play_history_v1';
  static const String _neteaseSearchAccountKey =
      'settings_privacy_netease_search_account_v1';
  static const String _neteasePlaybackAccountKey =
      'settings_privacy_netease_playback_account_v1';

  /// Bounds and default of the playback cache, in megabytes.
  static const int defaultAudioCacheLimitMb = 1024;
  static const int minAudioCacheLimitMb = 128;
  static const int maxAudioCacheLimitMb = 4096;

  final SharedPreferences _prefs;

  /// Whether tapping a track should open the full screen player right away.
  bool loadAutoOpenPlayer() => _prefs.getBool(_autoOpenPlayerKey) ?? false;

  Future<void> setAutoOpenPlayer(bool value) =>
      _prefs.setBool(_autoOpenPlayerKey, value);

  /// Brightness the app should use; follows the system until changed.
  AppThemeMode loadThemeMode() =>
      AppThemeMode.fromStorage(_prefs.getString(_themeModeKey));

  Future<void> setThemeMode(AppThemeMode mode) =>
      _prefs.setString(_themeModeKey, mode.name);

  /// Whether the theme should follow the system wallpaper/accent colour.
  bool loadDynamicColor() => _prefs.getBool(_dynamicColorKey) ?? false;

  Future<void> setDynamicColor(bool value) =>
      _prefs.setBool(_dynamicColorKey, value);

  /// Brand seed colour used when dynamic colour is off.
  ThemeSeed loadThemeSeed() =>
      ThemeSeed.fromStorage(_prefs.getString(ThemeSeed.storageKey));

  Future<void> setThemeSeed(ThemeSeed seed) =>
      _prefs.setString(ThemeSeed.storageKey, seed.name);

  /// Whether playback evens out the loudness of different tracks.
  bool loadVolumeLeveling() => _prefs.getBool(volumeLevelingKey) ?? false;

  Future<void> setVolumeLeveling(bool value) =>
      _prefs.setBool(volumeLevelingKey, value);

  /// Equalizer and loudness enhancer preferences.
  AudioEffectSettings loadAudioEffects() {
    final raw = _prefs.getString(_audioEffectsKey);
    if (raw == null || raw.isEmpty) return const AudioEffectSettings();
    try {
      return AudioEffectSettings.fromJson(JsonUtils.map(jsonDecode(raw)));
    } on FormatException {
      return const AudioEffectSettings();
    }
  }

  Future<void> setAudioEffects(AudioEffectSettings settings) =>
      _prefs.setString(_audioEffectsKey, jsonEncode(settings.toJson()));

  /// Folder downloads are saved to; `null` means the default Music folder.
  String? loadDownloadDirectory() => _prefs.getString(_downloadDirectoryKey);

  Future<void> setDownloadDirectory(String? path) => path == null
      ? _prefs.remove(_downloadDirectoryKey)
      : _prefs.setString(_downloadDirectoryKey, path);

  /// Sound quality requested for downloaded songs; defaults to 极高.
  NeteaseQuality loadDownloadQuality() =>
      NeteaseQuality.fromStorage(_prefs.getString(_downloadQualityKey));

  Future<void> setDownloadQuality(NeteaseQuality quality) =>
      _prefs.setString(_downloadQualityKey, quality.name);

  /// How often the release feed is polled for a newer version.
  UpdateCheckFrequency loadUpdateFrequency() =>
      UpdateCheckFrequency.fromStorage(_prefs.getString(_updateFrequencyKey));

  Future<void> setUpdateFrequency(UpdateCheckFrequency frequency) =>
      _prefs.setString(_updateFrequencyKey, frequency.name);

  /// When the release feed was last queried successfully; `null` if never.
  DateTime? loadLastUpdateCheck() {
    final millis = _prefs.getInt(_lastUpdateCheckKey);
    if (millis == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis);
  }

  Future<void> setLastUpdateCheck(DateTime time) =>
      _prefs.setInt(_lastUpdateCheckKey, time.millisecondsSinceEpoch);

  /// Size limit of the playback cache in megabytes.
  int loadAudioCacheLimitMb() =>
      _prefs.getInt(audioCacheLimitKey) ?? defaultAudioCacheLimitMb;

  Future<void> setAudioCacheLimitMb(int megabytes) =>
      _prefs.setInt(audioCacheLimitKey, megabytes);

  /// Sound quality to request for NetEase songs.
  NeteaseQuality loadNeteaseQuality() =>
      NeteaseQuality.fromStorage(_prefs.getString(NeteaseQuality.storageKey));

  Future<void> setNeteaseQuality(NeteaseQuality quality) =>
      _prefs.setString(NeteaseQuality.storageKey, quality.name);

  /// Whether search keywords are kept on the device.
  bool loadRecordSearchHistory() =>
      _prefs.getBool(_recordSearchHistoryKey) ?? true;

  Future<void> setRecordSearchHistory(bool value) =>
      _prefs.setBool(_recordSearchHistoryKey, value);

  /// Whether played tracks are kept on the device.
  bool loadRecordPlayHistory() => _prefs.getBool(_recordPlayHistoryKey) ?? true;

  Future<void> setRecordPlayHistory(bool value) =>
      _prefs.setBool(_recordPlayHistoryKey, value);

  /// Whether NetEase search requests carry the login session.
  bool loadNeteaseSearchAccount() =>
      _prefs.getBool(_neteaseSearchAccountKey) ?? true;

  Future<void> setNeteaseSearchAccount(bool value) =>
      _prefs.setBool(_neteaseSearchAccountKey, value);

  /// Whether NetEase stream resolution requests carry the login session.
  bool loadNeteasePlaybackAccount() =>
      _prefs.getBool(_neteasePlaybackAccountKey) ?? true;

  Future<void> setNeteasePlaybackAccount(bool value) =>
      _prefs.setBool(_neteasePlaybackAccountKey, value);

  /// Preferences cleared by [resetToDefaults]; account cookies, local
  /// playlists, history, downloads and cached media are not in this list.
  static const List<String> _resettableKeys = [
    _autoOpenPlayerKey,
    _themeModeKey,
    _dynamicColorKey,
    ThemeSeed.storageKey,
    _audioEffectsKey,
    volumeLevelingKey,
    _downloadDirectoryKey,
    _downloadQualityKey,
    _updateFrequencyKey,
    _lastUpdateCheckKey,
    audioCacheLimitKey,
    _recordSearchHistoryKey,
    _recordPlayHistoryKey,
    _neteaseSearchAccountKey,
    _neteasePlaybackAccountKey,
    NeteaseQuality.storageKey,
  ];

  /// Restores every app preference to its default while keeping the login
  /// session and local data (playlists, history, downloads, cache).
  ///
  /// [extraKeys] lets callers clear preference keys owned by other modules
  /// (e.g. lyric display settings stored by `lyric_provider.dart`).
  Future<void> resetToDefaults({Iterable<String> extraKeys = const []}) async {
    for (final key in [..._resettableKeys, ...extraKeys]) {
      await _prefs.remove(key);
    }
  }
}
