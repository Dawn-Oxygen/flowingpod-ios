import 'package:flowingpod/core/models/song_lyric.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Persisted lyric sync offset in milliseconds (-5000..5000, Lumen-style).
final NotifierProvider<LyricOffsetController, int> lyricOffsetProvider =
    NotifierProvider<LyricOffsetController, int>(LyricOffsetController.new);

class LyricOffsetController extends Notifier<int> {
  static const prefsKey = 'netease_lyric_offset_ms';
  static const minMs = -5000;
  static const maxMs = 5000;

  @override
  int build() {
    final raw = ref.watch(sharedPreferencesProvider).getInt(prefsKey) ?? 0;
    return raw.clamp(minMs, maxMs);
  }

  Future<void> setOffsetMs(int value) async {
    final clamped = value.clamp(minMs, maxMs);
    state = clamped;
    await ref.read(sharedPreferencesProvider).setInt(prefsKey, clamped);
  }

  Future<void> reset() => setOffsetMs(0);
}

/// Whether lyric translations are rendered beneath each line.
final NotifierProvider<ShowLyricTranslationController, bool>
showLyricTranslationProvider =
    NotifierProvider<ShowLyricTranslationController, bool>(
      ShowLyricTranslationController.new,
    );

class ShowLyricTranslationController extends Notifier<bool> {
  static const prefsKey = 'show_lyric_translation';

  @override
  bool build() =>
      ref.watch(sharedPreferencesProvider).getBool(prefsKey) ?? true;

  Future<void> toggle() async {
    final next = !state;
    state = next;
    await ref.read(sharedPreferencesProvider).setBool(prefsKey, next);
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    await ref.read(sharedPreferencesProvider).setBool(prefsKey, value);
  }
}

/// Whether lyric romanization (音译 / 罗马音) is rendered beneath each line.
final NotifierProvider<ShowLyricRomanizationController, bool>
showLyricRomanizationProvider =
    NotifierProvider<ShowLyricRomanizationController, bool>(
      ShowLyricRomanizationController.new,
    );

class ShowLyricRomanizationController extends Notifier<bool> {
  static const prefsKey = 'show_lyric_romanization';

  @override
  bool build() =>
      ref.watch(sharedPreferencesProvider).getBool(prefsKey) ?? false;

  Future<void> toggle() async {
    final next = !state;
    state = next;
    await ref.read(sharedPreferencesProvider).setBool(prefsKey, next);
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    await ref.read(sharedPreferencesProvider).setBool(prefsKey, value);
  }
}

/// Persisted lyric font scale (0.8x..1.4x of the default lyric size).
final NotifierProvider<LyricFontScaleController, double>
lyricFontScaleProvider =
    NotifierProvider<LyricFontScaleController, double>(
      LyricFontScaleController.new,
    );

class LyricFontScaleController extends Notifier<double> {
  static const prefsKey = 'lyric_font_scale_v1';
  static const minScale = 0.8;
  static const maxScale = 1.4;
  static const defaultScale = 1.0;

  @override
  double build() {
    final raw =
        ref.watch(sharedPreferencesProvider).getDouble(prefsKey) ??
        defaultScale;
    return raw.clamp(minScale, maxScale).toDouble();
  }

  Future<void> setScale(double value) async {
    final clamped = value.clamp(minScale, maxScale).toDouble();
    final rounded = (clamped * 100).round() / 100;
    state = rounded;
    await ref.read(sharedPreferencesProvider).setDouble(prefsKey, rounded);
  }

  Future<void> reset() => setScale(defaultScale);
}

/// Timed lyrics of a NetEase song.
///
/// The repository keeps its own cache, so re-entering the lyrics view does not
/// hit the network again.
final neteaseLyricProvider = FutureProvider.family<SongLyric, int>(
  (ref, songId) => ref.watch(neteaseRepositoryProvider).fetchLyric(songId),
);
