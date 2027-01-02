import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/api/netease_cookie_store.dart';
import 'package:flowingpod/core/api/netease_endpoints.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_cloud.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/netease_user.dart';
import 'package:flowingpod/core/models/paged_result.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/core/models/update_check_frequency.dart';
import 'package:flowingpod/core/utils/responsive.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/data/services/cloud_upload_service.dart';
import 'package:flowingpod/features/discovery/playlist_square_page.dart';
import 'package:flowingpod/features/player/player_page.dart';
import 'package:flowingpod/features/profile/cloud_music_page.dart';
import 'package:flowingpod/features/search/netease_hot_search.dart';
import 'package:flowingpod/features/search/netease_typed_results.dart';
import 'package:flowingpod/features/search/search_page.dart';
import 'package:flowingpod/features/shell/app_shell.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/state/update_controller.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingClient extends NeteaseClient {
  _RecordingClient(super.cookies);

  final List<String> weapiCalls = [];
  final List<String> eapiCalls = [];
  final List<Map<String, Object?>> payloads = [];
  Map<String, dynamic> nextResponse = const {'code': 200};

  @override
  Future<Map<String, dynamic>> request(
    String path, {
    Map<String, Object?> data = const {},
    bool requireLogin = false,
    bool includeAccount = true,
  }) async {
    weapiCalls.add(path);
    payloads.add(data);
    return nextResponse;
  }

  @override
  Future<Map<String, dynamic>> requestEapi(
    String path, {
    Map<String, Object?> data = const {},
    bool requireLogin = false,
    bool includeAccount = true,
  }) async {
    eapiCalls.add(path);
    payloads.add(data);
    return nextResponse;
  }
}

class _FakeRepo extends NeteaseRepository {
  _FakeRepo(super.client);

  List<NeteaseLyricSearchItem> lyricResults = const [];
  final List<Map<String, Object?>> lyricSearches = [];
  String defaultKeyword = '';

  List<MediaTrack> searchSongsResult = const [];
  final List<String> searchKeywords = [];

  CloudUploadCheck checkResult = const CloudUploadCheck(
    needUpload: true,
    songId: 9001,
  );
  CloudUploadToken tokenResult = const CloudUploadToken(
    bucket: 'test-bucket',
    objectKey: 'dir/object.mp3',
    token: 'nos-token',
    resourceId: 'res-1',
  );
  int submitResult = 9002;
  final List<Map<String, Object?>> checkCalls = [];
  final List<Map<String, Object?>> tokenCalls = [];
  final List<Map<String, Object?>> submitCalls = [];
  final List<int> publishedIds = [];
  bool failCheck = false;

  List<MediaTrack> cloudTracks = const [];
  int cloudFetchCount = 0;
  final List<Map<String, Object?>> matchCalls = [];

  Map<int, PagedResult<NeteasePlaylist>> playlistPages = {};

  @override
  Future<PagedResult<NeteasePlaylist>> fetchCategoryPlaylists({
    String category = '全部',
    int page = 1,
    int pageSize = 30,
    String order = 'hot',
  }) async =>
      playlistPages[page] ??
      PagedResult(
        items: const [],
        page: page,
        hasMore: false,
        total: 0,
      );

  @override
  Future<List<NeteaseLyricSearchItem>> searchLyrics(
    String keyword, {
    int page = 1,
    bool includeAccount = true,
  }) async {
    lyricSearches.add({'keyword': keyword, 'page': page});
    return lyricResults;
  }

  @override
  Future<String> fetchDefaultSearchKeyword() async => defaultKeyword;

  @override
  Future<PagedResult<MediaTrack>> searchSongs({
    required String keyword,
    int page = 1,
    bool includeAccount = true,
  }) async {
    searchKeywords.add(keyword);
    return PagedResult(
      items: searchSongsResult,
      page: page,
      hasMore: false,
      total: searchSongsResult.length,
    );
  }

  @override
  Future<CloudUploadCheck> checkCloudUpload({
    required String md5,
    required int length,
    String ext = '',
    int bitrate = 999000,
  }) async {
    checkCalls.add({
      'md5': md5,
      'length': length,
      'ext': ext,
      'bitrate': bitrate,
    });
    if (failCheck) {
      throw const ApiException(code: 400, message: '云盘空间不足');
    }
    return checkResult;
  }

  @override
  Future<CloudUploadToken> allocCloudUploadToken({
    required String filename,
    required String md5,
    required String ext,
  }) async {
    tokenCalls.add({'filename': filename, 'md5': md5, 'ext': ext});
    return tokenResult;
  }

  @override
  Future<int> submitCloudUploadInfo({
    required String resourceId,
    required String songId,
    required String md5,
    required String filename,
    required String title,
    required String artist,
    required String album,
  }) async {
    submitCalls.add({
      'resourceId': resourceId,
      'songId': songId,
      'md5': md5,
      'filename': filename,
      'title': title,
      'artist': artist,
      'album': album,
    });
    return submitResult;
  }

  @override
  Future<void> publishCloudSong(int songId) async {
    publishedIds.add(songId);
  }

  @override
  Future<List<MediaTrack>> fetchUserCloud({
    int limit = 30,
    int offset = 0,
  }) async {
    cloudFetchCount++;
    return offset == 0 ? cloudTracks : const [];
  }

  @override
  Future<void> matchCloudSong({
    required int userId,
    required int cloudSongId,
    required int adjustSongId,
  }) async {
    matchCalls.add({
      'userId': userId,
      'cloudSongId': cloudSongId,
      'adjustSongId': adjustSongId,
    });
  }
}

class _FakeTransport implements CloudUploadTransport {
  final List<Map<String, Object?>> uploads = [];

  @override
  Future<void> upload({
    required String url,
    required Map<String, String> headers,
    required Uint8List bytes,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    uploads.add({
      'url': url,
      'headers': headers,
      'bytes': bytes,
    });
    onSendProgress?.call(bytes.length ~/ 2, bytes.length);
    onSendProgress?.call(bytes.length, bytes.length);
  }
}

class _FakeAuth extends NeteaseAuthController {
  _FakeAuth(this.userId);

  final int? userId;

  @override
  NeteaseAuthState build() => NeteaseAuthState(
    initialized: true,
    user: userId == null ? null : NeteaseUser(userId: userId!, nickname: '我'),
  );
}

class _IdlePlayer extends PlayerController {
  static final List<MediaTrack> playedSingles = [];

  @override
  PlayerState build() => const PlayerState();

  @override
  Future<void> playTrack(MediaTrack track) async {
    playedSingles.add(track);
  }
}

class _NeverUpdateFrequency extends UpdateFrequencyController {
  @override
  UpdateCheckFrequency build() => UpdateCheckFrequency.never;
}

Widget _wrap(
  Widget home, {
  required SharedPreferences prefs,
  required NeteaseClient client,
  required NeteaseRepository repo,
  NeteaseAuthController Function()? auth,
  List<Override> extra = const [],
}) => ProviderScope(
  overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    neteaseClientProvider.overrideWithValue(client),
    neteaseRepositoryProvider.overrideWithValue(repo),
    neteaseAuthProvider.overrideWith(auth ?? () => _FakeAuth(null)),
    playerStateProvider.overrideWith(_IdlePlayer.new),
    playbackPositionProvider.overrideWithValue(
      const AsyncValue.data(Duration.zero),
    ),
    ...extra,
  ],
  child: MaterialApp(home: home),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    _IdlePlayer.playedSingles.clear();
  });

  Future<_RecordingClient> recordingClient() async =>
      _RecordingClient(await NeteaseCookieStore.load(prefs));

  group('歌词搜索与搜索发现', () {
    test('searchLyrics sends type 1006 and strips highlight tags', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'result': {
          'songs': [
            {
              'id': 77,
              'name': '晴天',
              'ar': [
                {'id': 1, 'name': '周杰伦'},
              ],
              'al': {'id': 2, 'name': '叶惠美', 'picUrl': 'https://img/c'},
              'dt': 269000,
              'lyric': '故事的小黄花 <em>晴天</em> &amp; 雨',
            },
            {'id': 0, 'name': '无效'},
          ],
        },
      };
      final repo = NeteaseRepository(client);
      final items = await repo.searchLyrics('晴天');

      expect(client.weapiCalls.single, '/cloudsearch/pc');
      expect(client.payloads.single['type'], 1006);
      expect(client.payloads.single['s'], '晴天');
      expect(items, hasLength(1));
      expect(items.single.track.songId, 77);
      expect(items.single.track.title, '晴天');
      expect(items.single.track.artist, '周杰伦');
      expect(items.single.lyric, '故事的小黄花 晴天 & 雨');
    });

    test('searchLyrics falls back to a lyrics array', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'result': {
          'lyrics': [
            {'id': 78, 'name': '歌', 'lyric': '片段'},
          ],
        },
      };
      final repo = NeteaseRepository(client);
      final items = await repo.searchLyrics('片段');
      expect(items.single.track.songId, 78);
      expect(items.single.lyric, '片段');
    });

    test('plainSnippet removes tags and restores entities', () {
      expect(
        NeteaseLyricSearchItem.plainSnippet(
          '<em>你</em>&apos;好&quot;&lt;3&gt;',
        ),
        "你'好\"<3>",
      );
    });

    test('fetchDefaultSearchKeyword uses eapi and parses realkeyword', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'data': {'realkeyword': '默认词', 'showKeyword': '展示词'},
      };
      final repo = NeteaseRepository(client);
      expect(await repo.fetchDefaultSearchKeyword(), '默认词');
      expect(client.eapiCalls.single, '/api/search/defaultkeyword/get');

      client.nextResponse = {
        'code': 200,
        'data': {'showKeyword': '展示词'},
      };
      expect(await repo.fetchDefaultSearchKeyword(), '展示词');
    });

    testWidgets('lyric category renders snippets and plays on tap', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..lyricResults = const [
          NeteaseLyricSearchItem(
            track: MediaTrack(
              songId: 77,
              title: '晴天',
              artist: '周杰伦',
              cover: '',
            ),
            lyric: '故事的小黄花',
          ),
        ];
      await tester.pumpWidget(
        _wrap(
          const Scaffold(
            body: NeteaseTypedResults(
              category: NeteaseSearchCategory.lyric,
              keyword: '晴天',
            ),
          ),
          prefs: prefs,
          client: client,
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('晴天'), findsOneWidget);
      expect(find.text('周杰伦'), findsOneWidget);
      expect(find.text('故事的小黄花'), findsOneWidget);

      await tester.tap(find.text('晴天'));
      await tester.pump();
      expect(_IdlePlayer.playedSingles.single.songId, 77);
    });

    testWidgets('empty search page shows discovery chips and default hint', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      await tester.pumpWidget(
        _wrap(
          const SearchPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          extra: [
            hotSearchesProvider.overrideWith(
              (ref) async => const [
                NeteaseHotSearchItem(keyword: '周杰伦', score: 50000),
                NeteaseHotSearchItem(keyword: '林俊杰', score: 30000),
              ],
            ),
            defaultSearchKeywordProvider.overrideWith((ref) async => '周杰伦'),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('搜索发现'), findsOneWidget);
      expect(find.text('网易云热搜'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ActionChip),
          matching: find.text('林俊杰'),
        ),
        findsOneWidget,
      );
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.decoration?.hintText, contains('周杰伦'));

      await tester.tap(find.text('林俊杰').first);
      await tester.pumpAndSettle();
      expect(repo.searchKeywords, ['林俊杰']);
    });
  });

  group('云盘上传与匹配', () {
    test('cloud upload endpoints send expected payloads', () async {
      final client = await recordingClient();
      final repo = NeteaseRepository(client);

      client.nextResponse = {
        'code': 200,
        'needUpload': true,
        'songId': 9001,
      };
      final check = await repo.checkCloudUpload(
        md5: 'abc',
        length: 123,
        ext: 'mp3',
      );
      expect(client.eapiCalls.single, '/api/cloud/upload/check');
      expect(client.payloads.single['md5'], 'abc');
      expect(client.payloads.single['length'], 123);
      expect(client.payloads.single['ext'], 'mp3');
      expect(client.payloads.single['songId'], '0');
      expect(client.payloads.single['version'], 1);
      expect(check.needUpload, isTrue);
      expect(check.songId, 9001);

      client.nextResponse = {
        'code': 200,
        'result': {
          'bucket': 'b',
          'objectKey': 'k/1.mp3',
          'token': 'tok',
          'resourceId': 'res',
        },
      };
      final token = await repo.allocCloudUploadToken(
        filename: '周杰伦 - 晴天.mp3',
        md5: 'abc',
        ext: 'mp3',
      );
      expect(client.weapiCalls.single, '/nos/token/alloc');
      expect(client.payloads.last['bucket'], NeteaseEndpoints.cloudBucket);
      expect(client.payloads.last['filename'], '周杰伦-晴天');
      expect(client.payloads.last['type'], 'audio');
      expect(client.payloads.last['nos_product'], 3);
      expect(token.bucket, 'b');
      expect(token.objectKey, 'k/1.mp3');
      expect(token.token, 'tok');
      expect(token.resourceId, 'res');

      client.nextResponse = {'code': 200, 'songId': 9002};
      final songId = await repo.submitCloudUploadInfo(
        resourceId: 'res',
        songId: '9001',
        md5: 'abc',
        filename: 'a.mp3',
        title: '歌.名',
        artist: 'A/B',
        album: '未知专辑',
      );
      expect(client.eapiCalls.last, '/api/upload/cloud/info/v2');
      expect(client.payloads.last['songid'], '9001');
      expect(client.payloads.last['song'], '歌 名');
      expect(client.payloads.last['artist'], 'A B');
      expect(songId, 9002);

      client.nextResponse = {'code': 200};
      await repo.publishCloudSong(9002);
      expect(client.eapiCalls.last, '/api/cloud/pub/v2');
      expect(client.payloads.last['songid'], '9002');

      await repo.matchCloudSong(
        userId: 7,
        cloudSongId: 501,
        adjustSongId: 8001,
      );
      expect(client.weapiCalls.last, '/cloud/user/song/match');
      expect(client.payloads.last['userId'], 7);
      expect(client.payloads.last['songId'], 501);
      expect(client.payloads.last['adjustSongId'], 8001);
    });

    test('parseCloudTrackMetadata splits artist and title', () {
      final full = parseCloudTrackMetadata('周杰伦 - 晴天.mp3');
      expect(full.title, '晴天');
      expect(full.artist, '周杰伦');
      expect(full.album, '未知专辑');

      final plain = parseCloudTrackMetadata('纯歌名.flac');
      expect(plain.title, '纯歌名');
      expect(plain.artist, '未知歌手');

      final multi = parseCloudTrackMetadata('A - B - C.mp3');
      expect(multi.artist, 'A');
      expect(multi.title, 'B - C');
    });

    test('CloudUploadService uploads through check/token/NOS/info/publish', () async {
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      final transport = _FakeTransport();
      final service = CloudUploadService(repo, transport: transport);
      final bytes = Uint8List.fromList([1, 2, 3, 4]);
      final md5 = crypto.md5.convert(bytes).toString();
      final progress = <double>[];

      final songId = await service.uploadBytes(
        filename: '周杰伦 - 晴天.mp3',
        bytes: bytes,
        onProgress: progress.add,
      );

      expect(songId, 9002);
      expect(repo.checkCalls.single['md5'], md5);
      expect(repo.checkCalls.single['length'], 4);
      expect(repo.checkCalls.single['ext'], 'mp3');
      expect(repo.tokenCalls.single['filename'], '周杰伦 - 晴天.mp3');

      final upload = transport.uploads.single;
      expect(
        upload['url'],
        'http://45.127.129.8/test-bucket/dir%2Fobject.mp3'
        '?version=1.0&offset=0&complete=true',
      );
      final headers = upload['headers'] as Map<String, String>;
      expect(headers['x-nos-token'], 'nos-token');
      expect(headers['Content-MD5'], md5);
      expect(headers['Content-Type'], 'audio/mpeg');
      expect(upload['bytes'], bytes);

      expect(repo.submitCalls.single['resourceId'], 'res-1');
      expect(repo.submitCalls.single['songId'], '9001');
      expect(repo.submitCalls.single['title'], '晴天');
      expect(repo.submitCalls.single['artist'], '周杰伦');
      expect(repo.publishedIds, [9002]);
      expect(progress.first, 0);
      expect(progress.last, 1);
      expect(progress, contains(0.5));
    });

    test('CloudUploadService skips NOS upload when file already exists', () async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..checkResult = const CloudUploadCheck(needUpload: false, songId: 9001)
        ..submitResult = 9003;
      final transport = _FakeTransport();
      final service = CloudUploadService(repo, transport: transport);

      final songId = await service.uploadBytes(
        filename: '本地歌.mp3',
        bytes: Uint8List.fromList([9, 8]),
      );

      expect(songId, 9003);
      expect(transport.uploads, isEmpty);
      expect(repo.submitCalls, hasLength(1));
      expect(repo.publishedIds, [9003]);
    });

    test('CloudUploadService surfaces API failures as user messages', () async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)..failCheck = true;
      final service = CloudUploadService(repo, transport: _FakeTransport());

      await expectLater(
        service.uploadBytes(
          filename: '失败.mp3',
          bytes: Uint8List.fromList([1]),
        ),
        throwsA(
          isA<CloudUploadException>().having(
            (error) => error.message,
            'message',
            '云盘空间不足',
          ),
        ),
      );
    });

    testWidgets('cloud page uploads a picked file and refreshes', (tester) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..cloudTracks = const [
          MediaTrack(songId: 501, title: '云盘歌', artist: '歌手', cover: ''),
        ];
      final transport = _FakeTransport();
      final service = CloudUploadService(repo, transport: transport);
      final picked = PickedCloudFile(
        name: '周杰伦 - 晴天.mp3',
        readBytes: () async => Uint8List.fromList([1, 2, 3]),
      );
      await tester.pumpWidget(
        _wrap(
          const CloudMusicPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
          extra: [
            cloudUploadServiceProvider.overrideWithValue(service),
            cloudFilePickerProvider.overrideWithValue(() async => picked),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('云盘歌'), findsOneWidget);
      expect(repo.cloudFetchCount, 1);

      await tester.tap(find.byTooltip('上传到云盘'));
      await tester.pumpAndSettle();

      expect(transport.uploads, hasLength(1));
      expect(repo.submitCalls.single['title'], '晴天');
      expect(repo.publishedIds, [9002]);
      expect(find.text('已上传到云盘'), findsOneWidget);
      expect(repo.cloudFetchCount, 2);
    });

    testWidgets('cloud page matches a cloud track with a searched song', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..cloudTracks = const [
          MediaTrack(songId: 501, title: '云盘歌', artist: '歌手', cover: ''),
        ]
        ..searchSongsResult = const [
          MediaTrack(songId: 8001, title: '晴天', artist: '周杰伦', cover: ''),
        ];
      await tester.pumpWidget(
        _wrap(
          const CloudMusicPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('匹配歌曲'));
      await tester.pumpAndSettle();
      expect(find.text('匹配云盘歌曲'), findsOneWidget);
      expect(find.textContaining('当前云盘歌曲：云盘歌'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '晴天');
      await tester.tap(find.widgetWithText(FilledButton, '搜索'));
      await tester.pumpAndSettle();
      final resultTile = find.descendant(
        of: find.byType(ListTile),
        matching: find.text('晴天'),
      );
      expect(resultTile, findsOneWidget);

      await tester.tap(resultTile);
      await tester.pumpAndSettle();

      expect(repo.matchCalls.single, {
        'userId': 7,
        'cloudSongId': 501,
        'adjustSongId': 8001,
      });
      expect(find.text('已匹配为「晴天」'), findsOneWidget);
      expect(repo.cloudFetchCount, 2);
    });
  });

  group('iPad / 横屏自适应', () {
    test('responsiveGridColumns scales with width and clamps', () {
      expect(
        responsiveGridColumns(328, minTileWidth: 170, min: 2, max: 5),
        2,
      );
      expect(
        responsiveGridColumns(768, minTileWidth: 170, min: 2, max: 5),
        4,
      );
      expect(
        responsiveGridColumns(1200, minTileWidth: 170, min: 2, max: 5),
        5,
      );
      expect(
        responsiveGridColumns(0, minTileWidth: 170, min: 2, max: 5),
        2,
      );
      expect(
        responsiveGridColumns(double.infinity, minTileWidth: 170, min: 2, max: 5),
        2,
      );
    });

    testWidgets('wide shell uses a NavigationRail instead of bottom tabs', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      await tester.pumpWidget(
        _wrap(
          const AppShell(),
          prefs: prefs,
          client: client,
          repo: repo,
          extra: [
            updateFrequencyProvider.overrideWith(_NeverUpdateFrequency.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('首页'), findsOneWidget);
      expect(find.text('媒体库'), findsOneWidget);
      expect(find.text('我的'), findsOneWidget);

      await tester.tap(find.text('媒体库'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<IndexedStack>(find.byType(IndexedStack)).index,
        1,
      );
    });

    testWidgets('narrow shell keeps the bottom navigation bar', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 914);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      await tester.pumpWidget(
        _wrap(
          const AppShell(),
          prefs: prefs,
          client: client,
          repo: repo,
          extra: [
            updateFrequencyProvider.overrideWith(_NeverUpdateFrequency.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
    });

    testWidgets('wide playlist square grid shows more columns', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..playlistPages = {
          1: const PagedResult(
            items: [
              NeteasePlaylist(id: 1, name: '歌单一'),
              NeteasePlaylist(id: 2, name: '歌单二'),
            ],
            page: 1,
            hasMore: false,
            total: 2,
          ),
        };
      await tester.pumpWidget(
        _wrap(
          const PlaylistSquarePage(),
          prefs: prefs,
          client: client,
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, 5);
    });

    testWidgets('player page adapts to a short landscape viewport', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      const track = MediaTrack(
        songId: 2,
        title: '横屏歌曲',
        artist: '歌手',
        cover: '',
        duration: Duration(minutes: 3),
      );
      final client = await recordingClient();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseClientProvider.overrideWithValue(client),
            playerStateProvider.overrideWith(_LandscapePlayer.new),
            playbackPositionProvider.overrideWithValue(
              const AsyncValue.data(Duration.zero),
            ),
          ],
          child: const MaterialApp(home: PlayerPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: '横屏播放页不应溢出');
      expect(find.text('横屏歌曲'), findsOneWidget);
      expect(find.byType(CoverImage), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(
        tester.getCenter(find.byType(CoverImage)).dx,
        lessThan(tester.getCenter(find.byIcon(Icons.play_arrow_rounded)).dx),
        reason: '横屏时封面应在左、播放控制应在右',
      );
      expect(track.songId, 2);
    });
  });
}

/// Reports a playing track for the landscape player test.
class _LandscapePlayer extends PlayerController {
  @override
  PlayerState build() => const PlayerState(
    queue: [
      MediaTrack(
        songId: 2,
        title: '横屏歌曲',
        artist: '歌手',
        cover: '',
        duration: Duration(minutes: 3),
      ),
    ],
    currentIndex: 0,
    playing: false,
    duration: Duration(minutes: 3),
  );
}
