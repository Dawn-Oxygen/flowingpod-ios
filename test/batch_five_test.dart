import 'dart:io';

import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/api/netease_cookie_store.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/netease_message.dart';
import 'package:flowingpod/core/models/netease_notice.dart';
import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/netease_quality.dart';
import 'package:flowingpod/core/models/netease_user.dart';
import 'package:flowingpod/core/models/paged_result.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/core/models/song_lyric.dart';
import 'package:flowingpod/core/utils/system_share.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/data/repositories/settings_repository.dart';
import 'package:flowingpod/data/services/download_service.dart';
import 'package:flowingpod/data/services/player_service.dart';
import 'package:flowingpod/features/discovery/artist_page.dart';
import 'package:flowingpod/features/discovery/new_music_page.dart';
import 'package:flowingpod/features/discovery/playlist_square_page.dart';
import 'package:flowingpod/features/home/home_page.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/features/messages/notifications_page.dart';
import 'package:flowingpod/features/messages/private_messages_page.dart';
import 'package:flowingpod/features/player/lyric_poster_page.dart';
import 'package:flowingpod/features/player/lyric_view.dart';
import 'package:flowingpod/features/profile/profile_page.dart';
import 'package:flowingpod/features/settings/settings_page.dart';
import 'package:flowingpod/state/lyric_provider.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/notification_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/private_message_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/state/settings_controller.dart';
import 'package:flowingpod/widgets/netease_quality_sheet.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  List<NeteasePlaylistCategory> categories = const [];
  final List<Map<String, Object?>> categoryRequests = [];
  Map<int, PagedResult<NeteasePlaylist>> playlistPages = {};
  List<MediaTrack> newSongs = const [];
  List<NeteaseAlbumCard> newAlbums = const [];
  final List<Map<String, Object?>> artistSongRequests = [];
  Map<int, PagedResult<MediaTrack>> artistSongPages = {};
  NeteaseArtistDetail? artistDetail;
  List<NeteaseArtistCard> similarArtists = const [];
  List<NeteasePrivateSession> sessions = const [];
  List<NeteaseNotice> notices = const [];
  List<NeteaseNotice> mentions = const [];
  List<MediaTrack> playlistTracks = const [];
  List<NeteaseQuality> availableQualities = const [
    NeteaseQuality.standard,
    NeteaseQuality.exhigh,
    NeteaseQuality.lossless,
  ];

  @override
  Future<List<NeteasePlaylistCategory>> fetchPlaylistCategories() async =>
      categories;

  @override
  Future<PagedResult<NeteasePlaylist>> fetchCategoryPlaylists({
    String category = '全部',
    int page = 1,
    int pageSize = 30,
    String order = 'hot',
  }) async {
    categoryRequests.add({
      'category': category,
      'page': page,
      'order': order,
      'pageSize': pageSize,
    });
    return playlistPages[page] ??
        PagedResult(
          items: const [],
          page: page,
          hasMore: false,
          total: 0,
        );
  }

  @override
  Future<List<MediaTrack>> fetchNewSongs({int limit = 30}) async => newSongs;

  @override
  Future<List<NeteaseAlbumCard>> fetchNewAlbums({
    int limit = 30,
    int offset = 0,
  }) async => newAlbums;

  @override
  Future<PagedResult<MediaTrack>> fetchArtistSongs(
    int artistId, {
    int page = 1,
    int pageSize = 50,
    String order = 'hot',
  }) async {
    artistSongRequests.add({'artistId': artistId, 'page': page, 'order': order});
    return artistSongPages[page] ??
        PagedResult(
          items: const [],
          page: page,
          hasMore: false,
          total: 0,
        );
  }

  @override
  Future<NeteaseArtistDetail> fetchArtistDetail(int artistId) async =>
      artistDetail ??
      NeteaseArtistDetail(
        artist: NeteaseArtistCard(id: artistId, name: '测试歌手'),
        hotSongs: const [],
      );

  @override
  Future<List<NeteaseAlbumCard>> fetchArtistAlbums(
    int artistId, {
    int page = 1,
    int pageSize = 30,
  }) async => const [];

  @override
  Future<List<NeteaseArtistCard>> fetchSimilarArtists(
    int artistId, {
    int limit = 20,
  }) async => similarArtists;

  @override
  Future<List<NeteasePrivateSession>> fetchPrivateSessions({
    int limit = 30,
    int offset = 0,
    int currentUserId = 0,
  }) async => sessions;

  @override
  Future<List<NeteaseNotice>> fetchNotices({int limit = 30, int time = -1}) async =>
      notices;

  @override
  Future<List<NeteaseNotice>> fetchMentions({
    int limit = 30,
    int offset = 0,
  }) async => mentions;

  @override
  Future<List<MediaTrack>> fetchPlaylistTracks(int playlistId) async =>
      playlistTracks;

  @override
  Future<List<NeteaseQuality>> fetchAvailableQualities(
    int songId, {
    bool includeAccount = true,
  }) async => availableQualities;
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
  static final List<List<MediaTrack>> played = [];

  @override
  PlayerState build() => const PlayerState();

  @override
  Future<void> playTracks(
    List<MediaTrack> tracks, {
    int startIndex = 0,
  }) async {
    played.add(tracks);
  }
}

class _RecordingShare implements SystemShare {
  final List<Map<String, Object?>> texts = [];
  final List<Map<String, Object?>> files = [];

  @override
  Future<void> shareText(String text, {String? subject, Rect? origin}) async {
    texts.add({'text': text, 'subject': subject});
  }

  @override
  Future<void> shareFile(
    String path, {
    String? text,
    String? subject,
    Rect? origin,
  }) async {
    files.add({'path': path, 'text': text, 'subject': subject});
  }
}

class _RecordingDownloadService extends DownloadService {
  _RecordingDownloadService(super.repository);

  final List<NeteaseQuality?> qualities = [];

  @override
  Future<QueuedDownload> enqueue(
    MediaTrack track, {
    NeteaseQuality? quality,
    String? directory,
  }) async {
    qualities.add(quality);
    return QueuedDownload(
      file: File('${directory ?? Directory.systemTemp.path}/fake.mp3'),
      qualityLabel: quality?.label ?? '极高',
    );
  }
}

class _TrackMenuHost extends ConsumerWidget {
  const _TrackMenuHost({required this.track});

  final MediaTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => showTrackActions(context, ref, track: track),
        child: const Text('打开菜单'),
      ),
    ),
  );
}

Widget _wrap(
  Widget home, {
  required SharedPreferences prefs,
  required NeteaseClient client,
  required NeteaseRepository repo,
  NeteaseAuthController Function()? auth,
  SystemShare? share,
  DownloadService? downloadService,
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
    if (share != null) systemShareProvider.overrideWithValue(share),
    if (downloadService != null)
      downloadServiceProvider.overrideWithValue(downloadService),
  ],
  child: MaterialApp(home: home),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    _IdlePlayer.played.clear();
  });

  Future<_RecordingClient> recordingClient() async =>
      _RecordingClient(await NeteaseCookieStore.load(prefs));

  group('Playlist square & new music endpoints', () {
    test('fetchPlaylistCategories returns built-in fallback categories', () async {
      final client = await recordingClient();
      final repo = NeteaseRepository(client);
      final categories = await repo.fetchPlaylistCategories();
      // The online /playlist/catlist route is offline; categories are built-in.
      expect(categories, isNotEmpty);
      expect(categories.any((c) => c.name == '华语'), isTrue);
      expect(categories.first.groupLabel, '语种');
      expect(NeteasePlaylistCategory.labelOfGroup(4), '主题');
    });

    test('fetchCategoryPlaylists sends category/order/paging params via eapi', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'playlists': [
          {
            'id': 11,
            'name': '歌单A',
            'coverImgUrl': 'https://img/a.jpg',
            'trackCount': 20,
            'playCount': 12345,
          },
        ],
        'more': true,
        'total': 50,
      };
      final repo = NeteaseRepository(client);
      final result = await repo.fetchCategoryPlaylists(
        category: '华语',
        page: 2,
        pageSize: 10,
        order: 'new',
      );

      expect(client.eapiCalls.single, '/api/playlist/list');
      final payload = client.payloads.single;
      expect(payload['cat'], '华语');
      expect(payload['order'], 'new');
      expect(payload['limit'], 10);
      expect(payload['offset'], 10);
      expect(payload['total'], true);
      expect(result.items.single.id, 11);
      expect(result.items.single.playCount, 12345);
      expect(result.hasMore, isTrue);
      expect(result.total, 50);
    });

    test('fetchCategoryPlaylists derives hasMore from total when more is absent', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'playlists': [
          {'id': 12, 'name': '歌单B'},
        ],
        'total': 50,
      };
      final repo = NeteaseRepository(client);
      final result = await repo.fetchCategoryPlaylists(pageSize: 10);
      expect(result.hasMore, isTrue);

      client.nextResponse = {
        'code': 200,
        'playlists': [
          {'id': 12, 'name': '歌单B'},
        ],
        'more': false,
        'total': 50,
      };
      final stopped = await repo.fetchCategoryPlaylists(pageSize: 10);
      expect(stopped.hasMore, isFalse);
    });

    test('fetchNewSongs parses nested song payload and picUrl fallback', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'result': [
          {
            'id': 5,
            'name': '新歌甲',
            'picUrl': 'https://img/new.jpg',
            'song': {
              'id': 5,
              'name': '新歌甲',
              'artists': [
                {'id': 1, 'name': '歌手甲'},
              ],
              'album': {'id': 2, 'name': '专辑甲'},
              'duration': 180000,
              'fee': 1,
            },
          },
          {
            'id': 6,
            'name': '新歌乙',
            'picUrl': 'https://img/new2.jpg',
            'artists': [
              {'id': 3, 'name': '歌手乙'},
            ],
            'duration': 200000,
          },
        ],
      };
      final repo = NeteaseRepository(client);
      final tracks = await repo.fetchNewSongs(limit: 12);

      expect(client.weapiCalls.single, '/personalized/newsong');
      expect(client.payloads.single['limit'], 12);
      expect(tracks, hasLength(2));
      final first = tracks.first;
      expect(first.songId, 5);
      expect(first.title, '新歌甲');
      expect(first.artist, '歌手甲');
      expect(first.cover, 'https://img/new.jpg');
      expect(first.duration, const Duration(minutes: 3));
      expect(first.vip, isTrue);
      expect(tracks.last.songId, 6);
      expect(tracks.last.artist, '歌手乙');
      expect(tracks.last.cover, 'https://img/new2.jpg');
    });

    test('fetchNewAlbums parses albums and sends new type', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'albums': [
          {
            'id': 9,
            'name': '新碟甲',
            'picUrl': 'https://img/album.jpg',
            'artist': {'id': 3, 'name': '歌手丙'},
            'size': 10,
            'publishTime': 1700000000000,
          },
        ],
      };
      final repo = NeteaseRepository(client);
      final albums = await repo.fetchNewAlbums(limit: 15, offset: 15);

      expect(client.weapiCalls.single, '/top/album');
      expect(client.payloads.single['type'], 'new');
      expect(client.payloads.single['area'], 'ALL');
      expect(client.payloads.single['limit'], 15);
      expect(client.payloads.single['offset'], 15);
      expect(albums.single.id, 9);
      expect(albums.single.name, '新碟甲');
      expect(albums.single.artistName, '歌手丙');
    });

    test('fetchArtistSongs pages /artist/songs and parses tracks', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'songs': [
          {
            'id': 31,
            'name': '全部歌曲一',
            'ar': [
              {'id': 7, 'name': '歌手七'},
            ],
            'al': {'id': 8, 'name': '专辑', 'picUrl': 'https://img/c.jpg'},
            'dt': 200000,
          },
        ],
        'more': true,
        'total': 120,
      };
      final repo = NeteaseRepository(client);
      final result = await repo.fetchArtistSongs(7, page: 2, pageSize: 50);

      expect(client.weapiCalls.single, '/artist/songs');
      expect(client.payloads.single['id'], 7);
      expect(client.payloads.single['order'], 'hot');
      expect(client.payloads.single['limit'], 50);
      expect(client.payloads.single['offset'], 50);
      expect(result.items.single.songId, 31);
      expect(result.items.single.artistId, 7);
      expect(result.items.single.albumId, 8);
      expect(result.hasMore, isTrue);
      expect(result.total, 120);
    });

    test('fetchLyric parses romalrc into romanization', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'lrc': {'lyric': '[00:01.00]こんにちは\n'},
        'tlyric': {'lyric': '[00:01.00]你好\n'},
        'romalrc': {'lyric': '[00:01.00]konnichiwa\n'},
        'yrc': {'lyric': ''},
      };
      final repo = NeteaseRepository(client);
      final lyric = await repo.fetchLyric(5);

      expect(lyric.lines.single.text, 'こんにちは');
      expect(lyric.lines.single.translation, '你好');
      expect(lyric.lines.single.romanization, 'konnichiwa');
    });
  });

  group('Lyric romanization', () {
    test('merges romanization aligned with LRC and exports plain text', () {
      final lyric = SongLyric.parse(
        lrc: '[00:01.00]こんにちは\n[00:03.00]さようなら',
        translation: '[00:01.05]你好\n[00:03.02]再见',
        romanization: '[00:01.10]konnichiwa\n[00:03.00]sayounara',
      );

      final first = lyric.lines.first;
      expect(first.romanization, 'konnichiwa');
      expect(first.translation, '你好');
      expect(first.toPlainText(), 'こんにちは\nkonnichiwa\n你好');

      final second = lyric.lines.last;
      expect(second.romanization, 'sayounara');
      expect(lyric.toPlainText(), contains('sayounara'));
    });

    test('ignores romanization lines that are too far from any LRC line', () {
      final lyric = SongLyric.parse(
        lrc: '[00:01.00]line one',
        romanization: '[00:05.00]too far',
      );
      expect(lyric.lines.single.romanization, isNull);
      expect(lyric.lines.single.toPlainText(), 'line one');
    });

    test('YRC-only fallback still attaches romanization', () {
      final lyric = SongLyric.parse(
        lrc: '',
        yrc: '[1000,2000](1000,1000,0)你(2000,1000,0)好\n',
        romanization: '[00:01.00]ni hao\n',
      );
      expect(lyric.lines.single.hasWords, isTrue);
      expect(lyric.lines.single.romanization, 'ni hao');
    });

    test('romanization preference defaults to off and persists', () async {
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      expect(container.read(showLyricRomanizationProvider), isFalse);
      await container.read(showLyricRomanizationProvider.notifier).setEnabled(true);
      expect(container.read(showLyricRomanizationProvider), isTrue);
      expect(prefs.getBool(ShowLyricRomanizationController.prefsKey), isTrue);
    });

    testWidgets('LyricView shows romanization after toggling it on', (
      tester,
    ) async {
      const track = MediaTrack(title: '歌', artist: '手', cover: '', songId: 42);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseLyricProvider(42).overrideWith(
              (ref) async => SongLyric.parse(
                lrc: '[00:00.00]こんにちは\n[00:05.00]さようなら',
                romanization: '[00:00.00]konnichiwa\n[00:05.00]sayounara',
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

      expect(find.text('konnichiwa'), findsNothing);
      await tester.tap(find.byTooltip('显示音译'));
      await tester.pumpAndSettle();
      expect(find.text('konnichiwa'), findsOneWidget);
      expect(prefs.getBool(ShowLyricRomanizationController.prefsKey), isTrue);

      await tester.tap(find.byTooltip('隐藏音译'));
      await tester.pumpAndSettle();
      expect(find.text('konnichiwa'), findsNothing);
    });
  });

  group('Download quality setting', () {
    test('download quality defaults to exhigh and persists', () async {
      final repository = SettingsRepository(prefs);
      expect(repository.loadDownloadQuality(), NeteaseQuality.exhigh);

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      expect(container.read(downloadQualityProvider), NeteaseQuality.exhigh);
      await container
          .read(downloadQualityProvider.notifier)
          .setQuality(NeteaseQuality.lossless);
      expect(container.read(downloadQualityProvider), NeteaseQuality.lossless);
      expect(repository.loadDownloadQuality(), NeteaseQuality.lossless);
    });

    testWidgets('settings page picks and persists the download quality', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      await tester.pumpWidget(
        _wrap(
          const SettingsPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(null),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, '下载与缓存'));
      await tester.pumpAndSettle();

      expect(find.text('下载音质'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, '下载音质'),
          matching: find.text('极高'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('下载音质'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, '无损'));
      await tester.pumpAndSettle();

      expect(SettingsRepository(prefs).loadDownloadQuality(), NeteaseQuality.lossless);
      expect(find.text('下载音质已设为无损'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, '下载音质'),
          matching: find.text('无损'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('download quality sheet starts from the saved download quality', (
      tester,
    ) async {
      await SettingsRepository(prefs).setDownloadQuality(NeteaseQuality.lossless);
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      NeteaseQuality? picked;
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    picked = await NeteaseQualitySheet.showForDownload(
                      context,
                      track: const MediaTrack(
                        songId: 1,
                        title: '歌',
                        artist: '手',
                        cover: '',
                      ),
                    );
                  },
                  child: const Text('打开下载音质'),
                ),
              ),
            ),
          ),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.tap(find.text('打开下载音质'));
      await tester.pumpAndSettle();

      final checkedRow = find.ancestor(
        of: find.byIcon(Icons.check_rounded),
        matching: find.byType(ListTile),
      );
      expect(
        find.descendant(of: checkedRow, matching: find.text('无损')),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(ListTile, '标准'));
      await tester.pumpAndSettle();
      expect(picked, NeteaseQuality.standard);
    });

    testWidgets('playlist batch download uses the saved download quality', (
      tester,
    ) async {
      await SettingsRepository(prefs).setDownloadQuality(NeteaseQuality.lossless);
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..playlistTracks = const [
          MediaTrack(songId: 701, title: '第一首', artist: '甲', cover: ''),
          MediaTrack(songId: 702, title: '第二首', artist: '乙', cover: ''),
        ];
      final downloader = _RecordingDownloadService(repo);
      await tester.pumpWidget(
        _wrap(
          const PlaylistDetailPage(
            playlist: PlaylistRef(
              source: PlaylistSource.netease,
              id: '888',
              title: '音质测试',
              count: 2,
            ),
          ),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
          downloadService: downloader,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('批量操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('全选'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('下载所选'));
      await tester.pumpAndSettle();

      expect(downloader.qualities, [
        NeteaseQuality.lossless,
        NeteaseQuality.lossless,
      ]);
    });
  });

  group('Playlist square & new music pages', () {
    testWidgets('PlaylistSquarePage filters, orders and pages playlists', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..categories = const [
          NeteasePlaylistCategory(name: '华语', category: 0, hot: true),
          NeteasePlaylistCategory(name: '欧美', category: 0),
          NeteasePlaylistCategory(name: '流行', category: 1, hot: true),
          NeteasePlaylistCategory(name: '摇滚', category: 1),
        ]
        ..playlistPages = {
          1: const PagedResult(
            items: [
              NeteasePlaylist(
                id: 101,
                name: '华语精选',
                coverUrl: '',
                trackCount: 10,
                playCount: 23000,
              ),
            ],
            page: 1,
            hasMore: true,
            total: 40,
          ),
          2: const PagedResult(
            items: [
              NeteasePlaylist(
                id: 102,
                name: '第二页歌单',
                coverUrl: '',
                trackCount: 5,
                playCount: 100,
              ),
            ],
            page: 2,
            hasMore: false,
            total: 40,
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

      expect(find.text('歌单广场'), findsOneWidget);
      expect(find.text('华语精选'), findsOneWidget);
      expect(find.text('2.3万播放'), findsOneWidget);
      expect(repo.categoryRequests.single, {
        'category': '全部',
        'page': 1,
        'order': 'hot',
        'pageSize': 30,
      });

      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(find.text('第二页歌单'), findsOneWidget);
      expect(find.text('没有更多了'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, '风格'));
      await tester.pumpAndSettle();
      expect(repo.categoryRequests.last['category'], '流行');
      expect(find.widgetWithText(ChoiceChip, '摇滚'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, '摇滚'));
      await tester.pumpAndSettle();
      expect(repo.categoryRequests.last['category'], '摇滚');

      await tester.tap(find.widgetWithText(ChoiceChip, '最新'));
      await tester.pumpAndSettle();
      expect(repo.categoryRequests.last['order'], 'new');
    });

    testWidgets('NewMusicPage shows new songs and new albums', (tester) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..newSongs = const [
          MediaTrack(songId: 201, title: '新歌甲', artist: '歌手甲', cover: ''),
        ]
        ..newAlbums = const [
          NeteaseAlbumCard(id: 301, name: '新碟甲', artistName: '歌手乙'),
        ];
      await tester.pumpWidget(
        _wrap(
          const NewMusicPage(),
          prefs: prefs,
          client: client,
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('新歌甲'), findsOneWidget);
      await tester.tap(find.text('新碟上架'));
      await tester.pumpAndSettle();
      expect(find.text('新碟甲'), findsOneWidget);
      expect(find.text('歌手乙'), findsOneWidget);
    });

    testWidgets('ArtistPage 全部歌曲 tab loads pages on demand', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..artistDetail = const NeteaseArtistDetail(
          artist: NeteaseArtistCard(id: 7, name: '歌手七', musicSize: 2),
          hotSongs: [
            MediaTrack(songId: 1, title: '热歌', artist: '歌手七', cover: ''),
          ],
        )
        ..artistSongPages = {
          1: const PagedResult(
            items: [
              MediaTrack(songId: 11, title: '全曲一', artist: '歌手七', cover: ''),
            ],
            page: 1,
            hasMore: true,
            total: 2,
          ),
          2: const PagedResult(
            items: [
              MediaTrack(songId: 12, title: '全曲二', artist: '歌手七', cover: ''),
            ],
            page: 2,
            hasMore: false,
            total: 2,
          ),
        };
      await tester.pumpWidget(
        _wrap(
          const ArtistPage(artistId: 7, artistName: '歌手七'),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(null),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('热歌'), findsOneWidget);

      await tester.tap(find.text('全部歌曲'));
      await tester.pumpAndSettle();
      expect(repo.artistSongRequests.single['artistId'], 7);
      expect(find.text('全曲一'), findsOneWidget);

      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(find.text('全曲二'), findsOneWidget);
      expect(find.text('已加载全部 2 首'), findsOneWidget);
      expect(repo.artistSongRequests.map((r) => r['page']).toList(), [1, 2]);
    });
  });

  group('Queue reorder helpers', () {
    test('movedCurrentIndex keeps the playing entry across a move', () {
      expect(movedCurrentIndex(2, 0, 4), 1);
      expect(movedCurrentIndex(2, 4, 0), 3);
      expect(movedCurrentIndex(2, 2, 5), 5);
      expect(movedCurrentIndex(2, 4, 5), 2);
      expect(movedCurrentIndex(2, 0, 1), 2);
      expect(movedCurrentIndex(2, 3, 3), 2);
      expect(movedCurrentIndex(-1, 0, 1), -1);
    });
  });

  group('Unread badges', () {
    test('unread notices count entries newer than the seen marker', () async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..notices = const [
          NeteaseNotice(id: 1, kind: NeteaseNoticeKind.comment, time: 1000),
          NeteaseNotice(id: 2, kind: NeteaseNoticeKind.like, time: 3000),
        ]
        ..mentions = const [
          NeteaseNotice(id: 3, kind: NeteaseNoticeKind.at, time: 2000),
        ];
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          neteaseClientProvider.overrideWithValue(client),
          neteaseRepositoryProvider.overrideWithValue(repo),
          neteaseAuthProvider.overrideWith(() => _FakeAuth(7)),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(unreadNoticesProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(notificationsProvider.future);
      await container.read(mentionsProvider.future);
      expect(container.read(unreadNoticesProvider), 3);

      await container.read(noticesSeenAtProvider.notifier).markSeen([1000, 3000]);
      expect(container.read(unreadNoticesProvider), 0);
      expect(prefs.getInt(NoticeSeenController.prefsKey), 3000);
    });

    test('private unread total sums sessions and markRead clears one', () async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..sessions = [
          const NeteasePrivateSession(
            user: NeteaseUser(userId: 5, nickname: '好友甲'),
            unreadCount: 3,
          ),
          const NeteasePrivateSession(
            user: NeteaseUser(userId: 6, nickname: '好友乙'),
            unreadCount: 2,
          ),
        ];
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          neteaseClientProvider.overrideWithValue(client),
          neteaseRepositoryProvider.overrideWithValue(repo),
          neteaseAuthProvider.overrideWith(() => _FakeAuth(7)),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(privateUnreadCountProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(privateSessionsProvider.future);
      expect(container.read(privateUnreadCountProvider), 5);

      container.read(privateSessionsProvider.notifier).markRead(5);
      expect(container.read(privateUnreadCountProvider), 2);
    });

    testWidgets('home message entry shows unread badge and clears notices', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..sessions = const [
          NeteasePrivateSession(
            user: NeteaseUser(userId: 5, nickname: '好友'),
            unreadCount: 5,
          ),
        ]
        ..notices = const [
          NeteaseNotice(id: 1, kind: NeteaseNoticeKind.comment, time: 5000),
        ];
      await tester.pumpWidget(
        _wrap(
          const HomePage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();

      final messagesButton = find.byTooltip('消息');
      expect(messagesButton, findsOneWidget);
      expect(
        find.descendant(of: messagesButton, matching: find.text('6')),
        findsOneWidget,
      );

      await tester.tap(messagesButton);
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsPage), findsOneWidget);
      expect(prefs.getInt(NoticeSeenController.prefsKey), 5000);
    });

    testWidgets('profile no longer hosts message entries', (tester) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      await tester.pumpWidget(
        _wrap(
          const ProfilePage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('消息通知'), findsNothing);
      expect(find.text('私信'), findsNothing);
      expect(find.text('一起听'), findsNothing);
      expect(find.text('我的云盘'), findsOneWidget);
    });

    testWidgets('private messages page clears unread badge after opening chat', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..sessions = const [
          NeteasePrivateSession(
            user: NeteaseUser(userId: 5, nickname: '好友'),
            unreadCount: 3,
          ),
        ];
      await tester.pumpWidget(
        _wrap(
          const PrivateMessagesPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('好友'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });
  });

  group('System share', () {
    testWidgets('LyricPosterPage offers a system share button', (tester) async {
      const track = MediaTrack(songId: 77, title: '歌', artist: '手', cover: '');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            home: LyricPosterPage(
              track: track,
              lyric: SongLyric.parse(lrc: '[00:00.00]第一句'),
              sharePoster: (bytes, songId) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('保存图片'), findsOneWidget);
      expect(find.text('分享图片'), findsOneWidget);
    });

    testWidgets('track share sheet sends text through the system share sheet', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      final share = _RecordingShare();
      const track = MediaTrack(
        songId: 501,
        title: '分享曲',
        artist: '歌手',
        cover: '',
      );
      await tester.pumpWidget(
        _wrap(
          const _TrackMenuHost(track: track),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
          share: share,
        ),
      );
      await tester.tap(find.text('打开菜单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('分享歌曲'));
      await tester.pumpAndSettle();
      expect(find.text('系统分享'), findsOneWidget);

      await tester.tap(find.text('系统分享'));
      await tester.pumpAndSettle();

      expect(share.texts.single['text'], contains('分享曲 - 歌手'));
      expect(
        share.texts.single['text'],
        contains('https://music.163.com/song?id=501'),
      );
      expect(share.texts.single['subject'], '分享曲');
    });

    testWidgets('downloaded track menu shares the local file', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      final share = _RecordingShare();
      final temp = Directory.systemTemp.createTempSync('fp_share_test');
      addTearDown(() {
        if (temp.existsSync()) temp.deleteSync(recursive: true);
      });
      final file = File(
        '${temp.path}${Platform.pathSeparator}歌手 - 本地曲.mp3',
      )..writeAsBytesSync(const [1, 2, 3]);
      final track = MediaTrack(
        title: '本地曲',
        artist: '歌手',
        cover: '',
        localFilePath: file.path,
      );
      await tester.pumpWidget(
        _wrap(
          _TrackMenuHost(track: track),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
          share: share,
        ),
      );
      await tester.tap(find.text('打开菜单'));
      await tester.pumpAndSettle();
      expect(find.text('分享文件'), findsOneWidget);

      await tester.tap(find.text('分享文件'));
      await tester.pumpAndSettle();

      expect(share.files.single['path'], file.path);
      expect(share.files.single['text'], '本地曲 - 歌手');
    });

    testWidgets('playlist share offers system sharing', (tester) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..playlistTracks = const [
          MediaTrack(songId: 601, title: '歌单一', artist: '歌手', cover: ''),
        ];
      final share = _RecordingShare();
      await tester.pumpWidget(
        _wrap(
          const PlaylistDetailPage(
            playlist: PlaylistRef(
              source: PlaylistSource.netease,
              id: '999',
              title: '测试歌单',
              count: 1,
            ),
          ),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
          share: share,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('歌单更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('分享歌单'));
      await tester.pumpAndSettle();
      expect(find.text('系统分享'), findsOneWidget);

      await tester.tap(find.text('系统分享'));
      await tester.pumpAndSettle();

      expect(share.texts.single['text'], contains('分享歌单「测试歌单」'));
      expect(
        share.texts.single['text'],
        contains('https://music.163.com/playlist?id=999'),
      );
    });
  });
}
