import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/models/local_playlist.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/netease_quality.dart';
import 'package:flowingpod/core/models/netease_user.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/core/models/song_lyric.dart';
import 'package:flowingpod/core/utils/storage_paths.dart';
import 'package:flowingpod/data/repositories/local_playlist_repository.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/data/services/download_service.dart';
import 'package:flowingpod/features/discovery/comments_page.dart';
import 'package:flowingpod/features/library/downloads_tab.dart';
import 'package:flowingpod/features/library/playlists_tab.dart';
import 'package:flowingpod/features/player/lyric_view.dart';
import 'package:flowingpod/features/profile/user_assets_pages.dart';
import 'package:flowingpod/state/local_playlists_controller.dart';
import 'package:flowingpod/state/lyric_provider.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/netease_library_controllers.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingClient extends NeteaseClient {
  _RecordingClient(super.cookies);

  final List<String> paths = [];
  final List<Map<String, Object?>> requests = [];
  Map<String, dynamic> response = const {'code': 200};

  @override
  Future<Map<String, dynamic>> request(
    String path, {
    Map<String, Object?> data = const {},
    bool requireLogin = false,
    bool includeAccount = true,
  }) async {
    paths.add(path);
    requests.add(data);
    return response;
  }
}

class _SignedInAuth extends NeteaseAuthController {
  @override
  NeteaseAuthState build() => const NeteaseAuthState(
    initialized: true,
    user: NeteaseUser(userId: 7, nickname: '测试用户'),
  );
}

class _FakeLibraryRepository extends NeteaseRepository {
  _FakeLibraryRepository(super.client);

  bool loggedIn = true;
  final List<(int, bool)> likeCalls = [];
  bool failNextLike = false;

  final playlists = [
    const NeteasePlaylist(
      id: 1001,
      name: '我喜欢的音乐',
      userId: 7,
      specialType: 5,
    ),
    const NeteasePlaylist(id: 1002, name: '自建歌单', userId: 7),
    const NeteasePlaylist(
      id: 1003,
      name: '他人歌单',
      userId: 999,
      subscribed: true,
    ),
  ];

  @override
  bool get isLoggedIn => loggedIn;

  @override
  Future<List<NeteasePlaylist>> fetchUserPlaylists(int userId) async =>
      playlists;

  @override
  Future<List<MediaTrack>> fetchPlaylistTracks(int playlistId) async =>
      [const MediaTrack(songId: 11, title: '云红心的歌', artist: '歌手', cover: '')];

  @override
  Future<void> likeSong(int songId, {required bool like}) async {
    if (failNextLike) {
      failNextLike = false;
      throw const ApiException(code: 502, message: '网络繁忙');
    }
    likeCalls.add((songId, like));
  }
}

class _FakeCommentRepository extends NeteaseRepository {
  _FakeCommentRepository(super.client);

  final List<Map<String, Object?>> sent = [];

  @override
  Future<List<NeteaseComment>> fetchComments({
    required CommentResourceType type,
    required int resourceId,
    int page = 1,
    int pageSize = 20,
  }) async => const [
    NeteaseComment(commentId: 501, content: '前排留名', nickname: '网友甲'),
  ];

  @override
  Future<NeteaseComment?> sendComment({
    required CommentResourceType type,
    required int resourceId,
    required String content,
    int? replyToCommentId,
  }) async {
    sent.add({
      'content': content,
      'replyToCommentId': replyToCommentId,
      'resourceId': resourceId,
    });
    return null;
  }
}

class _FakeDownloadRepository extends NeteaseRepository {
  _FakeDownloadRepository(super.client);

  @override
  Future<NeteaseSongUrl?> fetchSongUrl(
    int songId, {
    NeteaseQuality quality = NeteaseQuality.exhigh,
    bool includeAccount = true,
  }) async => const NeteaseSongUrl(
    url: 'https://cdn.example.com/audio/song.mp3',
    level: NeteaseQuality.exhigh,
  );
}

class _FakeAssetRepository extends NeteaseRepository {
  _FakeAssetRepository(super.client);

  final recordTypes = <int>[];

  @override
  Future<List<MediaTrack>> fetchUserPlayRecord({
    required int userId,
    int type = 1,
  }) async {
    recordTypes.add(type);
    return const [
      MediaTrack(
        songId: 8,
        title: '排行歌曲',
        artist: '歌手X',
        cover: '',
        playCount: 42,
      ),
    ];
  }

  @override
  Future<List<NeteaseArtistCard>> fetchSubscribedArtists({
    int limit = 1000,
    int offset = 0,
  }) async => const [
    NeteaseArtistCard(id: 31, name: '收藏歌手一', musicSize: 20),
    NeteaseArtistCard(id: 32, name: '收藏歌手二', musicSize: 10),
  ];
}

class _ByteAdapter implements HttpClientAdapter {
  _ByteAdapter(this.bytes, {this.statusCode = 200});

  final List<int> bytes;
  final int statusCode;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(
    bytes,
    statusCode,
    headers: {
      Headers.contentLengthHeader: [bytes.length.toString()],
    },
  );

  @override
  void close({bool force = false}) {}
}

class _IdlePlayer extends PlayerController {
  @override
  PlayerState build() => const PlayerState();

  @override
  Future<void> playTracks(
    List<MediaTrack> tracks, {
    int startIndex = 0,
  }) async {}
}

Future<NeteaseClient> _createClient() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return NeteaseClient.create(prefs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NeteaseClient baseClient;

  setUpAll(() async {
    baseClient = await _createClient();
  });

  tearDown(() {
    StoragePaths.fallbackMusicDirectory = null;
  });

  group('Repository new endpoints & models', () {
    test('sendComment posts new comments and replies to the right paths', () async {
      final client = _RecordingClient(baseClient.cookies);
      client.response = {
        'code': 200,
        'data': {
          'comment': {
            'commentId': 99,
            'content': '好听',
            'user': {'nickname': '我'},
          },
        },
      };
      final repo = NeteaseRepository(client);

      final posted = await repo.sendComment(
        type: CommentResourceType.song,
        resourceId: 42,
        content: ' 好听 ',
      );
      expect(posted?.commentId, 99);
      expect(client.paths.last, '/resource/comments/add');
      expect(client.requests.last['threadId'], 'R_SO_4_42');
      expect(client.requests.last['content'], '好听');

      await repo.sendComment(
        type: CommentResourceType.playlist,
        resourceId: 7,
        content: '回复你',
        replyToCommentId: 88,
      );
      expect(client.paths.last, '/resource/comments/reply');
      expect(client.requests.last['threadId'], 'A_PL_0_7');
      expect(client.requests.last['commentId'], 88);

      await expectLater(
        repo.sendComment(
          type: CommentResourceType.song,
          resourceId: 42,
          content: '   ',
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test('fetchUserPlayRecord maps weekData (type 1) and allData (type 0)', () async {
      final client = _RecordingClient(baseClient.cookies);
      client.response = {
        'code': 200,
        'weekData': [
          {
            'playCount': 12,
            'song': {
              'id': 5,
              'name': '周榜歌',
              'ar': [
                {'id': 3, 'name': '歌手A'},
              ],
              'al': {'id': 9, 'name': '专辑A'},
            },
          },
        ],
        'allData': [
          {
            'playCount': 88,
            'song': {'id': 6, 'name': '总榜歌'},
          },
        ],
      };
      final repo = NeteaseRepository(client);

      final week = await repo.fetchUserPlayRecord(userId: 7, type: 1);
      expect(client.paths.last, '/v1/play/record');
      expect(client.requests.last['type'], 1);
      expect(week.single.title, '周榜歌');
      expect(week.single.playCount, 12);

      final all = await repo.fetchUserPlayRecord(userId: 7, type: 0);
      expect(all.single.title, '总榜歌');
      expect(all.single.playCount, 88);
    });

    test('fetchSubscribedArtists and fetchUserDetail parse payloads', () async {
      final client = _RecordingClient(baseClient.cookies);
      final repo = NeteaseRepository(client);

      client.response = {
        'code': 200,
        'artists': [
          {'id': 3, 'name': '周杰伦', 'musicSize': 200},
        ],
      };
      final artists = await repo.fetchSubscribedArtists();
      expect(artists.single.name, '周杰伦');
      expect(artists.single.musicSize, 200);

      client.response = {
        'code': 200,
        'follows': 12,
        'followeds': 34,
        'eventCount': 5,
        'profile': {'userId': 7, 'nickname': '云村人'},
      };
      final detail = await repo.fetchUserDetail(7);
      expect(client.paths.last, '/v1/user/detail/7');
      expect(detail.nickname, '云村人');
      expect(detail.follows, 12);
      expect(detail.followeds, 34);
      expect(detail.eventCount, 5);
    });

    test('MediaTrack localFilePath round-trips and keeps distinct local ids', () {
      const localA = MediaTrack(
        title: '本地A',
        artist: '歌手',
        cover: '',
        localFilePath: '/tmp/a.mp3',
      );
      const localB = MediaTrack(
        title: '本地B',
        artist: '歌手',
        cover: '',
        localFilePath: '/tmp/b.mp3',
      );
      expect(localA, isNot(localB));
      final restored = MediaTrack.fromJson(localA.toJson());
      expect(restored, localA);
      expect(restored.localFilePath, '/tmp/a.mp3');
    });
  });

  group('DownloadService direct download (non-Android path)', () {
    late Directory tempDir;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await SharedPreferences.getInstance();
      tempDir = await Directory.systemTemp.createTemp('flowingpod_dl_test');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('streams file to disk, removes .part and emits done event', () async {
      const bytes = [1, 2, 3, 4, 5, 6];
      final dio = Dio()..httpClientAdapter = _ByteAdapter(bytes);
      final service = DownloadService(
        _FakeDownloadRepository(baseClient),
        dio: dio,
        directDownload: true,
      );
      final events = <DownloadProgress>[];
      final sub = service.progressStream.listen(events.add);

      const track = MediaTrack(
        songId: 77,
        title: '夜曲',
        artist: '周杰伦',
        cover: '',
      );
      final result = await service.enqueue(track, directory: tempDir.path);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(result.file.path, endsWith('周杰伦 - 夜曲.mp3'));
      expect(await result.file.readAsBytes(), bytes);
      expect(File('${result.file.path}.part').existsSync(), isFalse);
      expect(service.activeDownloads, isEmpty);
      expect(events.any((event) => event.done), isTrue);
      service.dispose();
    });

    test('cleans .part and throws DownloadException on HTTP error', () async {
      final dio = Dio()..httpClientAdapter = _ByteAdapter(const [], statusCode: 503);
      final service = DownloadService(
        _FakeDownloadRepository(baseClient),
        dio: dio,
        directDownload: true,
      );

      const track = MediaTrack(
        songId: 78,
        title: '失败歌',
        artist: '歌手',
        cover: '',
      );
      await expectLater(
        service.enqueue(track, directory: tempDir.path),
        throwsA(isA<DownloadException>()),
      );
      final remaining = await tempDir.list().toList();
      expect(remaining, isEmpty);
      expect(service.activeDownloads, isEmpty);
      service.dispose();
    });

  });

  group('Cloud likes and playlist grouping', () {
    test('cloudLikedSongIdsProvider tracks cloud likes with rollback on error', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeLibraryRepository(baseClient);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          neteaseRepositoryProvider.overrideWithValue(repo),
          neteaseAuthProvider.overrideWith(_SignedInAuth.new),
        ],
      );
      addTearDown(container.dispose);

      final initial = await container.read(cloudLikedSongIdsProvider.future);
      expect(initial, contains(11));
      expect(
        container.read(
          trackFavouredProvider(
            const MediaTrack(songId: 11, title: '云红心的歌', artist: '歌手', cover: ''),
          ),
        ),
        isTrue,
      );

      final notifier = container.read(cloudLikedSongIdsProvider.notifier);
      await notifier.setLike(22, like: true);
      expect(repo.likeCalls, contains((22, true)));
      expect(container.read(cloudLikedSongIdsProvider).value, contains(22));

      repo.failNextLike = true;
      await expectLater(
        notifier.setLike(33, like: true),
        throwsA(isA<ApiException>()),
      );
      expect(container.read(cloudLikedSongIdsProvider).value, isNot(contains(33)));
    });

    testWidgets('PlaylistsTab separates created and subscribed NetEase lists', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeLibraryRepository(baseClient);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseRepositoryProvider.overrideWithValue(repo),
            neteaseAuthProvider.overrideWith(_SignedInAuth.new),
          ],
          child: const MaterialApp(home: Scaffold(body: PlaylistsTab())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('展开').first);
      await tester.pumpAndSettle();

      expect(find.text('我创建的 (2)'), findsOneWidget);
      expect(find.text('我收藏的 (1)'), findsOneWidget);

      await tester.longPress(find.text('他人歌单'));
      await tester.pumpAndSettle();
      expect(find.text('取消收藏歌单'), findsOneWidget);
      expect(find.text('重命名'), findsNothing);
    });
  });

  group('Lyrics translation toggle', () {
    testWidgets('toggle hides and restores translated lines', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const track = MediaTrack(songId: 42, title: '歌', artist: '手', cover: '');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseLyricProvider(42).overrideWith(
              (ref) async => SongLyric.parse(
                lrc: '[00:00.00]原文',
                translation: '[00:00.00]译文',
              ),
            ),
            playbackPositionProvider.overrideWithValue(
              const AsyncValue.data(Duration.zero),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: LyricView(track: track, onExit: () {})),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('译文'), findsOneWidget);

      await tester.tap(find.byTooltip('隐藏翻译'));
      await tester.pumpAndSettle();
      expect(find.text('译文'), findsNothing);
      expect(prefs.getBool('show_lyric_translation'), isFalse);

      await tester.tap(find.byTooltip('显示翻译'));
      await tester.pumpAndSettle();
      expect(find.text('译文'), findsOneWidget);
    });
  });

  group('Comments composer', () {
    testWidgets('sends a new comment and a reply via the input bar', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeCommentRepository(baseClient);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseRepositoryProvider.overrideWithValue(repo),
            neteaseAuthProvider.overrideWith(_SignedInAuth.new),
            playerStateProvider.overrideWith(_IdlePlayer.new),
            playbackPositionProvider.overrideWithValue(
              const AsyncValue.data(Duration.zero),
            ),
          ],
          child: const MaterialApp(
            home: CommentsPage(
              title: '测试歌',
              type: CommentResourceType.song,
              resourceId: 42,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('前排留名'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '写得好！');
      await tester.tap(find.byTooltip('发送评论'));
      await tester.pumpAndSettle();
      expect(repo.sent.single['content'], '写得好！');
      expect(repo.sent.single['replyToCommentId'], isNull);

      await tester.tap(find.text('回复'));
      await tester.pumpAndSettle();
      expect(find.textContaining('回复 @网友甲'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '同感');
      await tester.tap(find.byTooltip('发送评论'));
      await tester.pumpAndSettle();
      expect(repo.sent.length, 2);
      expect(repo.sent.last['content'], '同感');
      expect(repo.sent.last['replyToCommentId'], 501);
    });
  });

  group('User record and subscribed artists pages', () {
    testWidgets('UserRecordPage switches between week and all-time', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeAssetRepository(baseClient);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseRepositoryProvider.overrideWithValue(repo),
            playerStateProvider.overrideWith(_IdlePlayer.new),
            playbackPositionProvider.overrideWithValue(
              const AsyncValue.data(Duration.zero),
            ),
          ],
          child: const MaterialApp(home: UserRecordPage(userId: 7)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('排行歌曲'), findsOneWidget);
      expect(repo.recordTypes, [1]);

      await tester.tap(find.text('所有时间'));
      await tester.pumpAndSettle();
      expect(repo.recordTypes, [1, 0]);
    });

    testWidgets('SubscribedArtistsPage lists followed artists', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeAssetRepository(baseClient);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseRepositoryProvider.overrideWithValue(repo),
            playerStateProvider.overrideWith(_IdlePlayer.new),
            playbackPositionProvider.overrideWithValue(
              const AsyncValue.data(Duration.zero),
            ),
          ],
          child: const MaterialApp(home: SubscribedArtistsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('收藏的歌手 (2)'), findsOneWidget);
      expect(find.text('收藏歌手一'), findsOneWidget);
      expect(find.text('收藏歌手二'), findsOneWidget);
    });
  });

  group('DownloadsTab', () {
    testWidgets('lists downloaded files and matches library metadata', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tempDir = await Directory.systemTemp.createTemp('fp_dl_tab_test');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final musicFile = File('${tempDir.path}/周杰伦 - 夜曲.mp3');
      await musicFile.writeAsBytes(const [1, 2, 3]);
      await LocalPlaylistRepository(prefs).addTracks(
        LocalPlaylist.likedId,
        [const MediaTrack(songId: 77, title: '夜曲', artist: '周杰伦', cover: '')],
      );

      StoragePaths.fallbackMusicDirectory = tempDir.path;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            playerStateProvider.overrideWith(_IdlePlayer.new),
            playbackPositionProvider.overrideWithValue(
              const AsyncValue.data(Duration.zero),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: DownloadsTab())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('已下载 1 首'), findsOneWidget);
      expect(find.text('夜曲'), findsOneWidget);
      expect(find.text('周杰伦'), findsOneWidget);
    });
  });
}
