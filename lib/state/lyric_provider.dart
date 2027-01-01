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

/// Timed lyrics of a NetEase song.
///
/// The repository keeps its own cache, so re-entering the lyrics view does not
/// hit the network again.
final neteaseLyricProvider = FutureProvider.family<SongLyric, int>(
  (ref, songId) => ref.watch(neteaseRepositoryProvider).fetchLyric(songId),
);
