import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/data/repositories/local_history_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaTrack _track(int songId, {String? title}) =>
    MediaTrack(songId: songId, title: title ?? '曲目$songId', artist: '歌手', cover: '');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('LocalHistoryRepository', () {
    test('records newest first and moves repeats to the front', () async {
      final repo = LocalHistoryRepository(prefs);
      await repo.record(_track(1));
      await repo.record(_track(2));
      await repo.record(_track(1));
      final list = repo.load();
      expect(list.map((t) => t.songId).toList(), [1, 2]);
    });

    test('persists across repository instances and removes by id', () async {
      final repo = LocalHistoryRepository(prefs);
      await repo.record(_track(1, title: '歌一'));
      await repo.record(_track(2, title: '歌二'));
      final reloaded = LocalHistoryRepository(prefs);
      expect(reloaded.load().first.title, '歌二');
      await reloaded.remove(_track(2).id);
      expect(reloaded.load().single.songId, 1);
    });

    test('ignores tracks without a valid songId', () async {
      final repo = LocalHistoryRepository(prefs);
      await repo.record(const MediaTrack(title: '无效', artist: '', cover: ''));
      expect(repo.load(), isEmpty);
    });
  });
}
