import 'package:flowingpod/core/models/local_playlist.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/data/repositories/local_history_repository.dart';
import 'package:flowingpod/data/repositories/local_playlist_repository.dart';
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

  group('LocalPlaylistRepository', () {
    test('creates, renames, adds tracks and deduplicates', () async {
      final repo = LocalPlaylistRepository(prefs);
      await repo.create('我的歌单');
      final created = repo.load().last;
      await repo.addTracks(created.id, [_track(10), _track(20), _track(10)]);
      final loaded = repo.load().lastWhere((p) => p.id == created.id);
      expect(loaded.tracks.map((t) => t.songId).toList(), [10, 20]);

      await repo.rename(created.id, '改名歌单');
      expect(repo.load().lastWhere((p) => p.id == created.id).name, '改名歌单');
    });

    test('removes tracks and deletes custom playlist while keeping liked playlist', () async {
      final repo = LocalPlaylistRepository(prefs);
      await repo.addTracks(LocalPlaylist.likedId, [_track(10), _track(20)]);
      await repo.removeTracks(LocalPlaylist.likedId, [_track(10)]);
      final liked = repo.load().firstWhere((p) => p.id == LocalPlaylist.likedId);
      expect(liked.tracks.single.songId, 20);

      final createdList = await repo.create('临时歌单');
      final id = createdList.last.id;
      await repo.remove(id);
      expect(repo.load().any((p) => p.id == id), isFalse);
    });
  });
}
