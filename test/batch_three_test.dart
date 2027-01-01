import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/api/netease_account_store.dart';
import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/api/netease_cookie_store.dart';
import 'package:flowingpod/core/api/netease_endpoints.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_notice.dart';
import 'package:flowingpod/core/models/netease_radio.dart';
import 'package:flowingpod/core/models/netease_user.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/features/login/accounts_page.dart';
import 'package:flowingpod/features/login/netease_login_page.dart';
import 'package:flowingpod/features/messages/notifications_page.dart';
import 'package:flowingpod/features/podcast/podcast_page.dart';
import 'package:flowingpod/features/podcast/radio_detail_page.dart';
import 'package:flowingpod/state/account_controller.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeClient extends NeteaseClient {
  _FakeClient(super.cookies);

  final List<String> weapiCalls = [];
  final List<String> eapiCalls = [];
  final List<Map<String, Object?>> payloads = [];
  Map<String, dynamic> nextResponse = const {'code': 200};
  bool setSessionOnLogin = false;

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
    if (setSessionOnLogin && path == NeteaseEndpoints.passwordLoginApi) {
      await cookies.mergeHeader('MUSIC_U=fake_token; __csrf=fake_csrf');
    }
    return nextResponse;
  }
}

class _FakeAuth extends NeteaseAuthController {
  _FakeAuth(this.userId);

  final int? userId;

  @override
  NeteaseAuthState build() => NeteaseAuthState(
    initialized: true,
    user: userId == null
        ? null
        : NeteaseUser(userId: userId!, nickname: '我'),
  );
}

class _FakeQrController extends NeteaseQrController {
  @override
  NeteaseQrViewState build() => const NeteaseQrViewState(
    status: NeteaseQrViewStatus.waiting,
    qrContent: 'https://music.163.com/login?codekey=test',
  );

  @override
  Future<void> start() async {}

  @override
  void setActive(bool active) {}
}

class _IdlePlayer extends PlayerController {
  static List<List<MediaTrack>> played = [];
  static int? lastStartIndex;

  @override
  PlayerState build() => const PlayerState();

  @override
  Future<void> playTracks(
    List<MediaTrack> tracks, {
    int startIndex = 0,
  }) async {
    played.add(tracks);
    lastStartIndex = startIndex;
  }
}

class _FakeThreeRepo extends NeteaseRepository {
  _FakeThreeRepo(super.client);

  final List<(int, bool)> subCalls = [];

  @override
  Future<List<NeteaseRadioCategory>> fetchDjCategories() async => const [
    NeteaseRadioCategory(id: 1, name: '音乐'),
    NeteaseRadioCategory(id: 2, name: '故事'),
  ];

  @override
  Future<List<NeteaseRadio>> fetchRecommendedRadios() async => const [
    NeteaseRadio(
      id: 11,
      name: '推荐电台',
      djName: 'DJ甲',
      programCount: 10,
    ),
  ];

  @override
  Future<List<NeteaseRadio>> fetchHotRadios({
    int limit = 30,
    int offset = 0,
  }) async => const [NeteaseRadio(id: 12, name: '热门电台', djName: 'DJ乙')];

  @override
  Future<List<NeteaseRadio>> fetchCategoryHotRadios({
    required int categoryId,
    int limit = 30,
    int offset = 0,
  }) async => [NeteaseRadio(id: 20 + categoryId, name: '分类电台$categoryId')];

  @override
  Future<NeteaseRadio> fetchRadioDetail(int radioId) async => NeteaseRadio(
    id: radioId,
    name: '深夜电台',
    djName: 'DJ甲',
    description: '陪你入睡的电台',
    programCount: 2,
    subCount: 1200,
  );

  @override
  Future<List<NeteaseDjProgram>> fetchRadioPrograms({
    required int radioId,
    int limit = 30,
    int offset = 0,
  }) async => [
    NeteaseDjProgram(
      id: 1,
      name: '第一期',
      radioId: radioId,
      duration: const Duration(minutes: 5),
      track: const MediaTrack(
        songId: 501,
        title: '第一期',
        artist: 'DJ甲',
        cover: '',
      ),
    ),
    NeteaseDjProgram(
      id: 2,
      name: '第二期',
      radioId: radioId,
      duration: const Duration(minutes: 6),
      track: const MediaTrack(
        songId: 502,
        title: '第二期',
        artist: 'DJ甲',
        cover: '',
      ),
    ),
  ];

  @override
  Future<List<NeteaseRadio>> fetchSubscribedRadios({
    int limit = 50,
    int offset = 0,
  }) async => const [NeteaseRadio(id: 12, name: '我的订阅电台')];

  @override
  Future<void> subscribeRadio(int radioId, {required bool subscribe}) async {
    subCalls.add((radioId, subscribe));
  }

  @override
  Future<List<NeteaseNotice>> fetchNotices({int limit = 30, int time = -1}) async =>
      const [
        NeteaseNotice(
          id: 1,
          kind: NeteaseNoticeKind.comment,
          senderId: 88,
          senderName: '网友甲',
          content: '这首真好听',
          time: 1700000000000,
        ),
      ];

  @override
  Future<List<NeteaseNotice>> fetchMentions({int limit = 30, int offset = 0}) async =>
      const [
        NeteaseNotice(
          id: 2,
          kind: NeteaseNoticeKind.at,
          senderId: 99,
          senderName: '好友乙',
          content: '来听这首歌',
        ),
      ];
}

class _SwitchRepo extends NeteaseRepository {
  _SwitchRepo(this.client, this.users) : super(client);

  final NeteaseClient client;
  final Map<String, NeteaseUser> users;

  @override
  bool get isLoggedIn => (client.cookies['MUSIC_U'] ?? '').isNotEmpty;

  @override
  Future<NeteaseUser?> fetchCurrentUser() async =>
      users[client.cookies['MUSIC_U']];

  @override
  void clearQualityCache() {}
}

class _FakeLoginRepo extends NeteaseRepository {
  _FakeLoginRepo(this.client) : super(client);

  final NeteaseClient client;
  final List<(String, String)> calls = [];
  bool loggedIn = false;

  @override
  bool get isLoggedIn => loggedIn;

  @override
  Future<void> loginWithPassword({
    required String account,
    required String password,
  }) async {
    calls.add((account, password));
    loggedIn = true;
    await client.cookies.mergeHeader('MUSIC_U=session_token; __csrf=csrf_token');
  }

  @override
  Future<NeteaseUser?> fetchCurrentUser() async => loggedIn
      ? const NeteaseUser(userId: 7, nickname: '测试号')
      : null;

  @override
  Future<String> createQrKey() async =>
      throw const ApiException(code: -1, message: 'qr disabled');

  @override
  void clearQualityCache() {}
}

Widget _wrapPage(
  Widget home, {
  required SharedPreferences prefs,
  required NeteaseClient client,
  required NeteaseRepository repo,
  required NeteaseAuthController Function() auth,
}) => ProviderScope(
  overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    neteaseClientProvider.overrideWithValue(client),
    neteaseRepositoryProvider.overrideWithValue(repo),
    neteaseAuthProvider.overrideWith(auth),
    playerStateProvider.overrideWith(_IdlePlayer.new),
    playbackPositionProvider.overrideWithValue(
      const AsyncValue.data(Duration.zero),
    ),
  ],
  child: MaterialApp(home: home),
);

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<_FakeClient> fakeClient() async =>
      _FakeClient(await NeteaseCookieStore.load(prefs));

  group('Cookie header parsing', () {
    test('accepts Cookie prefix, newlines, attributes and quotes', () {
      final parsed = NeteaseCookieStore.parseCookieHeader(
        'Cookie: MUSIC_U="token123"; Path=/; HttpOnly\n'
        '__csrf=csrf456; Max-Age=100',
      );
      expect(parsed, {'MUSIC_U': 'token123', '__csrf': 'csrf456'});
    });

    test('importCookieHeader requires MUSIC_U and persists session', () async {
      final store = await NeteaseCookieStore.load(prefs);
      await expectLater(
        store.importCookieHeader('__csrf=only'),
        throwsFormatException,
      );
      await store.importCookieHeader('MUSIC_U=token123; __csrf=csrf456');
      expect(store.hasSession, isTrue);
      expect(store['__csrf'], 'csrf456');
    });
  });

  group('NeteaseAccountStore', () {
    test('upserts, deduplicates, keeps newest five and removes', () async {
      final store = NeteaseAccountStore(prefs);
      for (var i = 0; i < 6; i++) {
        await store.upsert(
          NeteaseSavedAccount(
            userId: i,
            nickname: '账号$i',
            cookies: {'MUSIC_U': 'token$i'},
            savedAt: i,
          ),
        );
      }
      final saved = await store.load();
      expect(saved.length, 5);
      expect(saved.first.userId, 5);
      expect(saved.last.userId, 1);

      await store.upsert(
        NeteaseSavedAccount(
          userId: 5,
          nickname: '账号5-改名',
          cookies: {'MUSIC_U': 'token5'},
          savedAt: 99,
        ),
      );
      final updated = await store.load();
      expect(updated.length, 5);
      expect(updated.first.nickname, '账号5-改名');

      await store.remove(5);
      final remaining = await store.load();
      expect(remaining.any((account) => account.userId == 5), isFalse);
      expect(remaining.length, 4);
    });
  });

  group('Login repository methods', () {
    test('loginWithPassword hashes password and stores session', () async {
      final client = await fakeClient();
      client.setSessionOnLogin = true;
      final repo = NeteaseRepository(client);
      await repo.loginWithPassword(
        account: ' tester@example.com ',
        password: 'secret',
      );
      expect(client.eapiCalls.single, '/api/w/login');
      final payload = client.payloads.single;
      expect(payload['username'], 'tester@example.com');
      expect(
        payload['password'],
        crypto.md5.convert(utf8.encode('secret')).toString(),
      );
      expect(repo.isLoggedIn, isTrue);
    });

    test('loginWithPassword maps code 502 to wrong credentials', () async {
      final client = await fakeClient()
        ..nextResponse = {'code': 502, 'msg': '密码错误'};
      final repo = NeteaseRepository(client);
      await expectLater(
        repo.loginWithPassword(account: 'a@b.com', password: 'bad'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            '账号或密码错误',
          ),
        ),
      );
    });

    test('loginWithCookie imports MUSIC_U and rejects incomplete input', () async {
      final client = await fakeClient();
      final repo = NeteaseRepository(client);
      await expectLater(
        repo.loginWithCookie('__csrf=only'),
        throwsFormatException,
      );
      await repo.loginWithCookie('MUSIC_U=token123; __csrf=csrf123');
      expect(repo.isLoggedIn, isTrue);
      expect(client.cookies['__csrf'], 'csrf123');
    });
  });

  group('Notification models and repository', () {
    test('parses numeric and text notice types', () {
      final comment = NeteaseNotice.fromJson({
        'msgid': 11,
        'type': 1,
        'time': 1700000000000,
        'user': {'userId': 88, 'nickname': '网友甲', 'avatarUrl': 'avatar'},
        'comment': {'content': '好听'},
      });
      expect(comment.kind, NeteaseNoticeKind.comment);
      expect(comment.senderId, 88);
      expect(comment.senderName, '网友甲');
      expect(comment.actionLabel, '评论了你');
      expect(comment.summary, '好听');

      final reply = NeteaseNotice.fromJson({'id': 1, 'type': 2});
      expect(reply.kind, NeteaseNoticeKind.reply);
      final like = NeteaseNotice.fromJson({'id': 2, 'type': 3});
      expect(like.kind, NeteaseNoticeKind.like);
      final mention = NeteaseNotice.fromJson({
        'id': 3,
        'type': 'at',
        'event': {
          'user': {'userId': 9, 'nickname': '动态用户'},
          'content': '来听歌',
        },
      });
      expect(mention.kind, NeteaseNoticeKind.at);
      expect(mention.senderId, 9);
      expect(mention.senderName, '动态用户');
      expect(mention.content, '来听歌');
    });

    test('fetchNotices and fetchMentions call expected endpoints', () async {
      final client = await fakeClient()
        ..nextResponse = {
          'code': 200,
          'notices': [
            {
              'msgid': 11,
              'type': 1,
              'time': 1700000000000,
              'user': {'userId': 88, 'nickname': '网友甲'},
              'comment': {'content': '好听'},
            },
          ],
        };
      final repo = NeteaseRepository(client);
      final notices = await repo.fetchNotices();
      expect(client.weapiCalls.last, '/msg/notices');
      expect(client.payloads.last['limit'], 30);
      expect(notices.single.senderName, '网友甲');

      client.nextResponse = {
        'code': 200,
        'forwards': [
          {
            'id': 3,
            'forwards': '@我 看这个',
            'time': 1,
            'user': {'userId': 99, 'nickname': '好友乙'},
          },
        ],
      };
      final mentions = await repo.fetchMentions(offset: 20);
      expect(client.weapiCalls.last, '/forwards/get');
      expect(client.payloads.last['offset'], 20);
      expect(mentions.single.kind, NeteaseNoticeKind.at);
      expect(mentions.single.summary, '@我 看这个');
    });
  });

  group('Podcast models and repository', () {
    test('radio and program models parse nested fields', () {
      final radio = NeteaseRadio.fromJson({
        'id': 10,
        'name': '深夜电台',
        'picUrl': 'https://img/radio.jpg',
        'desc': '安静的歌',
        'programCount': 12,
        'subCount': 3456,
        'dj': {'nickname': 'DJ甲'},
        'subed': true,
      });
      expect(radio.id, 10);
      expect(radio.name, '深夜电台');
      expect(radio.djName, 'DJ甲');
      expect(radio.subscribed, isTrue);
      expect(radio.coverUrl, 'https://img/radio.jpg');

      final program = NeteaseDjProgram.fromJson({
        'id': 31,
        'name': '第一期',
        'duration': 180000,
        'playCount': 100,
        'radio': {'id': 10, 'name': '深夜电台'},
        'mainSong': {
          'id': 501,
          'name': '第一期音频',
          'dt': 180000,
          'fee': 1,
          'ar': [
            {'id': 3, 'name': '主播'},
          ],
          'al': {'id': 4, 'name': '专辑', 'picUrl': 'https://img/cover.jpg'},
        },
      });
      expect(program.id, 31);
      expect(program.coverUrl, 'https://img/cover.jpg');
      expect(program.duration, const Duration(minutes: 3));
      expect(program.track?.songId, 501);
      expect(program.track?.title, '第一期');
      expect(program.track?.artist, '主播');
      expect(program.track?.vip, isTrue);
    });

    test('radio endpoints send expected paths and parse responses', () async {
      final client = await fakeClient();
      final repo = NeteaseRepository(client);

      client.nextResponse = {
        'code': 200,
        'categories': [
          {'id': 1, 'name': '音乐'},
        ],
      };
      final categories = await repo.fetchDjCategories();
      expect(client.weapiCalls.last, '/djradio/category/get');
      expect(categories.single.name, '音乐');

      client.nextResponse = {
        'code': 200,
        'data': [
          {
            'id': 10,
            'name': '推荐电台',
            'dj': {'nickname': 'DJ甲'},
          },
        ],
      };
      final recommended = await repo.fetchRecommendedRadios();
      expect(client.weapiCalls.last, '/djradio/recommend/v1');
      expect(recommended.single.name, '推荐电台');

      client.nextResponse = {
        'code': 200,
        'radios': [
          {'id': 11, 'name': '热门电台'},
        ],
      };
      final hot = await repo.fetchHotRadios();
      expect(client.weapiCalls.last, '/djradio/hot/v1');
      expect(hot.single.id, 11);

      client.nextResponse = {
        'code': 200,
        'radios': [
          {'id': 12, 'name': '分类热门'},
        ],
      };
      final byCategory = await repo.fetchCategoryHotRadios(categoryId: 3);
      expect(client.weapiCalls.last, '/djradio/hot');
      expect(client.payloads.last['cateId'], 3);
      expect(byCategory.single.name, '分类热门');

      client.nextResponse = {
        'code': 200,
        'data': {
          'id': 12,
          'name': '详情电台',
          'desc': '描述',
          'programCount': 2,
        },
      };
      final detail = await repo.fetchRadioDetail(12);
      expect(client.weapiCalls.last, '/djradio/v2/get');
      expect(detail.description, '描述');

      client.nextResponse = {
        'code': 200,
        'programs': [
          {
            'id': 31,
            'name': '第一期',
            'duration': 180000,
            'radio': {'id': 12, 'name': '详情电台'},
            'mainSong': {
              'id': 501,
              'name': '第一期',
              'dt': 180000,
              'ar': [
                {'id': 3, 'name': '主播'},
              ],
              'al': {'id': 4, 'name': '专辑', 'picUrl': 'https://img/c.jpg'},
            },
          },
        ],
      };
      final programs = await repo.fetchRadioPrograms(radioId: 12);
      expect(client.weapiCalls.last, '/dj/program/byradio');
      expect(programs.single.track?.songId, 501);

      client.nextResponse = {
        'code': 200,
        'djRadios': [
          {'id': 11, 'name': '热门电台'},
        ],
      };
      final subscribed = await repo.fetchSubscribedRadios();
      expect(client.weapiCalls.last, '/djradio/get/subed');
      expect(subscribed.single.name, '热门电台');

      await repo.subscribeRadio(11, subscribe: true);
      expect(client.weapiCalls.last, '/djradio/sub');
      expect(client.payloads.last['id'], 11);
      await repo.subscribeRadio(11, subscribe: false);
      expect(client.weapiCalls.last, '/djradio/unsub');
    });
  });

  group('SavedAccountsController', () {
    test('switches account, restores cookies and remembers previous', () async {
      final client = await NeteaseClient.create(prefs);
      await client.cookies.mergeHeader('MUSIC_U=tokenA; __csrf=csrfA');
      final repo = _SwitchRepo(client, const {
        'tokenA': NeteaseUser(userId: 7, nickname: '账号A'),
        'tokenB': NeteaseUser(userId: 8, nickname: '账号B'),
      });
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          neteaseClientProvider.overrideWithValue(client),
          neteaseRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await container.read(neteaseAuthProvider.notifier).refresh();
      expect(container.read(neteaseAuthProvider).user?.userId, 7);
      await container.read(savedAccountsProvider.future);

      const target = NeteaseSavedAccount(
        userId: 8,
        nickname: '账号B',
        cookies: {'MUSIC_U': 'tokenB', '__csrf': 'csrfB'},
        savedAt: 1,
      );
      await container.read(savedAccountsProvider.notifier).switchTo(target);

      expect(client.cookies['MUSIC_U'], 'tokenB');
      expect(container.read(neteaseAuthProvider).user?.userId, 8);
      final saved = container.read(savedAccountsProvider).value ?? const [];
      expect(saved.map((account) => account.userId), containsAll([7, 8]));
    });
  });

  group('UI', () {
    late NeteaseClient client;

    setUp(() async {
      client = _FakeClient(await NeteaseCookieStore.load(prefs));
    });

    testWidgets('NotificationsPage shows notices, mentions and logged-out prompt', (
      tester,
    ) async {
      final repo = _FakeThreeRepo(client);
      await tester.pumpWidget(
        _wrapPage(
          const NotificationsPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('网友甲 评论了你'), findsOneWidget);
      expect(find.text('这首真好听'), findsOneWidget);

      await tester.tap(find.text('@我'));
      await tester.pumpAndSettle();
      expect(find.text('好友乙 提到了你'), findsOneWidget);
      expect(find.text('来听这首歌'), findsOneWidget);
    });

    testWidgets('NotificationsPage prompts when signed out', (tester) async {
      final repo = _FakeThreeRepo(client);
      await tester.pumpWidget(
        _wrapPage(
          const NotificationsPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(null),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('请先登录网易云账号查看消息通知'), findsOneWidget);
    });

    testWidgets('PodcastPage renders tabs and category radios', (tester) async {
      final repo = _FakeThreeRepo(client);
      await tester.pumpWidget(
        _wrapPage(
          const PodcastPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('推荐电台'), findsWidgets);
      expect(find.text('热门电台'), findsWidgets);

      await tester.tap(find.text('分类'));
      await tester.pumpAndSettle();
      expect(find.text('音乐'), findsOneWidget);
      expect(find.text('分类电台1'), findsOneWidget);

      await tester.tap(find.text('订阅'));
      await tester.pumpAndSettle();
      expect(find.text('我的订阅电台'), findsOneWidget);
    });

    testWidgets('RadioDetailPage plays programs and subscribes', (tester) async {
      _IdlePlayer.played = [];
      _IdlePlayer.lastStartIndex = null;
      final repo = _FakeThreeRepo(client);
      await tester.pumpWidget(
        _wrapPage(
          const RadioDetailPage(radioId: 12),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('深夜电台'), findsWidgets);
      expect(find.text('陪你入睡的电台'), findsOneWidget);

      await tester.tap(find.text('第二期'));
      await tester.pump();
      expect(_IdlePlayer.played, hasLength(1));
      expect(_IdlePlayer.played.single.length, 2);
      expect(_IdlePlayer.played.single.first.songId, 501);
      expect(_IdlePlayer.lastStartIndex, 1);

      await tester.tap(find.text('收藏电台'));
      await tester.pumpAndSettle();
      expect(repo.subCalls.single, (12, true));
      expect(find.text('已收藏电台'), findsWidgets);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('AccountsPage lists saved accounts and marks current one', (
      tester,
    ) async {
      final store = NeteaseAccountStore(prefs);
      await store.upsert(
        const NeteaseSavedAccount(
          userId: 7,
          nickname: '当前用户',
          cookies: {'MUSIC_U': 'tokenA'},
          savedAt: 2,
        ),
      );
      await store.upsert(
        const NeteaseSavedAccount(
          userId: 8,
          nickname: '小号',
          cookies: {'MUSIC_U': 'tokenB'},
          savedAt: 1,
        ),
      );
      await tester.pumpWidget(
        _wrapPage(
          const AccountsPage(),
          prefs: prefs,
          client: client,
          repo: _FakeThreeRepo(client),
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('当前用户'), findsOneWidget);
      expect(find.text('小号'), findsOneWidget);
      expect(find.text('当前登录'), findsOneWidget);
      expect(find.text('切换'), findsOneWidget);
    });

    testWidgets('Login page exposes password login and remembers the account', (
      tester,
    ) async {
      final loginClient = await NeteaseClient.create(prefs);
      final repo = _FakeLoginRepo(loginClient);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseClientProvider.overrideWithValue(loginClient),
            neteaseRepositoryProvider.overrideWithValue(repo),
            neteaseQrProvider.overrideWith(_FakeQrController.new),
            playerStateProvider.overrideWith(_IdlePlayer.new),
          ],
          child: const MaterialApp(home: NeteaseLoginPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('密码登录'), findsOneWidget);
      expect(find.text('Cookie 导入'), findsOneWidget);

      await tester.tap(find.text('密码登录'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('password_account_field')),
        'tester@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('password_input_field')),
        'secret123',
      );
      await tester.tap(find.byKey(const Key('password_login_button')));
      await tester.pumpAndSettle();

      expect(repo.calls.single, ('tester@example.com', 'secret123'));
      final saved = await NeteaseAccountStore(prefs).load();
      expect(saved.single.userId, 7);
      expect(saved.single.nickname, '测试号');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}
