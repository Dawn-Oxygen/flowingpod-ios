import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/data/repositories/local_downloads_repository.dart';
import 'package:flowingpod/data/repositories/local_history_repository.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/features/library/library_page.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Idle queue so pages that dock the mini player never touch the audio engine.
class _IdlePlayer extends PlayerController {
  @override
  PlayerState build() => const PlayerState();

  @override
  Future<void> playTracks(
    List<MediaTrack> tracks, {
    int startIndex = 0,
  }) async {}
}

class _FakePlaylistRepo extends NeteaseRepository {
  _FakePlaylistRepo(super.client);

  List<MediaTrack> tracks = const [];
  final List<List<int>> removed = [];

  @override
  Future<List<MediaTrack>> fetchPlaylistTracks(int playlistId) async => tracks;

  @override
  Future<void> removeTracksFromPlaylist(
    int playlistId,
    List<int> songIds,
  ) async {
    removed.add(songIds);
    tracks = [
      for (final track in tracks)
        if (!songIds.contains(track.songId)) track,
    ];
  }
}

const _played = MediaTrack(
  songId: 22,
  title: '本机播放过的歌曲',
  artist: 'UP主',
  cover: '',
);

Future<SharedPreferences> _seedPrefs() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await LocalHistoryRepository(prefs).record(_played);
  return prefs;
}

/// Signed-out NetEase client, so the cloud sections need no network.
late NeteaseClient _netease;

Widget _wrap(
  SharedPreferences prefs,
  Widget home, {
  NeteaseRepository? repo,
}) => ProviderScope(
  overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    neteaseClientProvider.overrideWithValue(_netease),
    if (repo != null) neteaseRepositoryProvider.overrideWithValue(repo),
    playerStateProvider.overrideWith(_IdlePlayer.new),
    playbackPositionProvider.overrideWithValue(
      const AsyncValue.data(Duration.zero),
    ),
  ],
  child: MaterialApp(home: home),
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    _netease = await NeteaseClient.create(prefs);
  });

  testWidgets('signed out, playlists ask to sign in and history stays local', (
    tester,
  ) async {
    final prefs = await _seedPrefs();
    await tester.pumpWidget(_wrap(prefs, const LibraryPage()));
    await tester.pumpAndSettle();

    expect(find.text('媒体库'), findsOneWidget);
    expect(find.text('歌单'), findsOneWidget);
    expect(find.text('播放历史'), findsOneWidget);
    expect(find.text('已下载'), findsOneWidget);
    expect(find.text('登录网易云账号后查看歌单'), findsOneWidget);
    expect(find.text('去登录'), findsOneWidget);

    await tester.tap(find.text('播放历史'));
    await tester.pumpAndSettle();

    expect(find.text(_played.title), findsOneWidget);
    expect(find.textContaining('共 1 条'), findsOneWidget);
  });

  test('LocalDownloadsRepository records and removes downloaded tracks', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = LocalDownloadsRepository(prefs);
    const track = MediaTrack(
      songId: 88,
      title: '下载的歌',
      artist: '歌手',
      cover: '',
    );

    await repo.record(track);
    expect(repo.load().single.songId, 88);
    expect(repo.load().single.title, '下载的歌');

    await repo.record(track.copyWith(title: '改名'));
    expect(repo.load().single.title, '改名');

    await repo.remove(88);
    expect(repo.load(), isEmpty);
  });

  testWidgets('long pressing a track enters batch mode and removes it', (
    tester,
  ) async {
    final prefs = await _seedPrefs();
    final repo = _FakePlaylistRepo(_netease)
      ..tracks = const [
        MediaTrack(songId: 11, title: '批量删除测试曲', artist: '歌手', cover: ''),
      ];
    await tester.pumpWidget(
      _wrap(
        prefs,
        const PlaylistDetailPage(
          playlist: PlaylistRef(
            source: PlaylistSource.netease,
            id: '321',
            title: '测试歌单',
            count: 1,
          ),
        ),
        repo: repo,
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.text('批量删除测试曲'));
    await tester.pumpAndSettle();
    expect(find.text('已选择 1 项'), findsOneWidget);

    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    expect(find.textContaining('删除选中的 1 首歌曲'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(repo.removed.single, [11]);
    expect(find.text('批量删除测试曲'), findsNothing);
  });
}
