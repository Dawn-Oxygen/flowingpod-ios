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

/// Timed lyrics of a NetEase song.
///
/// The repository keeps its own cache, so re-entering the lyrics view does not
/// hit the network again.
final neteaseLyricProvider = FutureProvider.family<SongLyric, int>(
  (ref, songId) => ref.watch(neteaseRepositoryProvider).fetchLyric(songId),
);
