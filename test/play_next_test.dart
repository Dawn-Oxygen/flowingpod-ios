import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/data/services/player_service.dart';
import 'package:flutter_test/flutter_test.dart';

MediaTrack _track(int songId) =>
    MediaTrack(songId: songId, title: '歌$songId', artist: '', cover: '');

List<int> _ids(List<MediaTrack> queue) => [for (final t in queue) t.songId];

void main() {
  group('planPlayNext', () {
    test('inserts an unqueued track directly after current', () {
      final plan = planPlayNext([_track(1), _track(2)], 0, _track(3))!;
      expect(_ids(plan.queue), [1, 3, 2]);
      expect(plan.currentIndex, 0);
    });

    test('moves an existing later track forward', () {
      final plan = planPlayNext([_track(1), _track(2), _track(3)], 0, _track(3))!;
      expect(_ids(plan.queue), [1, 3, 2]);
      expect(plan.currentIndex, 0);
    });

    test('moves an existing earlier track behind current', () {
      final plan = planPlayNext([_track(1), _track(2), _track(3)], 2, _track(1))!;
      expect(_ids(plan.queue), [2, 3, 1]);
      expect(plan.currentIndex, 1);
    });

    test('returns null when target is already current', () {
      expect(planPlayNext([_track(1)], 0, _track(1)), isNull);
    });
  });

  group('planAppendTracks', () {
    test('skips duplicates already queued and within batch', () {
      final appended = planAppendTracks(
        [_track(1), _track(2)],
        [_track(2), _track(3), _track(3), _track(4)],
      );
      expect(_ids(appended), [3, 4]);
    });
  });
}
