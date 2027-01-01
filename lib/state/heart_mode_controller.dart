import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Snapshot of an active 心动模式 session. Queue membership is read from
/// [playerStateProvider]; this only tracks the seed and recommended ids.
class HeartModeState {
  const HeartModeState({
    this.enabled = false,
    this.seedSongId = 0,
    this.recommendedIds = const <int>{},
  });

  final bool enabled;
  final int seedSongId;
  final Set<int> recommendedIds;

  bool isRecommended(int songId) =>
      enabled && songId != seedSongId && recommendedIds.contains(songId);
}

final NotifierProvider<HeartModeController, HeartModeState>
heartModeProvider = NotifierProvider<HeartModeController, HeartModeState>(
  HeartModeController.new,
);

class HeartModeController extends Notifier<HeartModeState> {
  @override
  HeartModeState build() => const HeartModeState();

  Future<int> enable({required MediaTrack seed, int playlistId = 0}) async {
    final recommended = await ref
        .read(neteaseRepositoryProvider)
        .fetchIntelligenceSongs(
          songId: seed.songId,
          playlistId: playlistId,
          count: 20,
        );
    final seen = <int>{seed.songId};
    final queue = <MediaTrack>[seed];
    for (final track in recommended) {
      if (track.songId <= 0 || !seen.add(track.songId)) continue;
      queue.add(track);
    }
    state = HeartModeState(
      enabled: true,
      seedSongId: seed.songId,
      recommendedIds: {for (final track in queue) track.songId},
    );
    await ref.read(playerStateProvider.notifier).playTracks(queue, startIndex: 0);
    return queue.length;
  }

  void disable() {
    if (!state.enabled) return;
    state = const HeartModeState();
  }
}
