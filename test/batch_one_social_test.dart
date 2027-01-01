import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/api/netease_crypto.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/netease_message.dart';
import 'package:flowingpod/core/models/netease_playlist.dart';
import 'package:flowingpod/core/models/netease_user.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/data/repositories/local_playlist_repository.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/features/discovery/album_page.dart';
import 'package:flowingpod/features/discovery/comments_page.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/features/library/playlist_import.dart';
import 'package:flowingpod/features/messages/chat_page.dart';
import 'package:flowingpod/features/messages/private_messages_page.dart';
import 'package:flowingpod/features/profile/user_social_pages.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pointycastle/api.dart';
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/ecb.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeClient extends NeteaseClient {
  _FakeClient(super.cookies);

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

class _IdlePlayer extends PlayerController {
  final List<List<MediaTrack>> playedQueues = [];

  @override
  PlayerState build() => const PlayerState();

  @override
  Future<void> playTracks(
    List<MediaTrack> tracks, {
    int startIndex = 0,
  }) async {
    playedQueues.add(tracks);
  }
}

class _FakeBatchRepo extends NeteaseRepository {
  _FakeBatchRepo(super.client);

  final List<(int, bool)> albumSubCalls = [];
  final List<(int, bool)> followCalls = [];
  final List<int> deletedCommentIds = [];
  final List<Map<String, Object?>> sentTexts = [];
  int? lastSortType;
  String? lastCursor;
  bool failNextPrivateSend = false;
  bool followedAlbum = false;
  bool followedUser = false;

  @override
  bool get isLoggedIn => true;

  @override
  Future<List<NeteasePrivateSession>> fetchPrivateSessions({
    int limit = 30,
    int offset = 0,
  }) async => const [
    NeteasePrivateSession(
      user: NeteaseUser(userId: 99, nickname: '好友小明'),
      lastMessage: NeteasePrivateMessage(
        id: 'm0',
        senderId: 99,
        receiverId: 7,
        time: 1700000000000,
        text: '今晚听歌了吗',
      ),
      lastTime: 1700000000000,
    ),
  ];

  List<NeteasePrivateMessage> history = [
    const NeteasePrivateMessage(
      id: 'h1',
      senderId: 99,
      receiverId: 7,
      time: 1700000000000,
      text: '在吗',
    ),
    const NeteasePrivateMessage(
      id: 'h2',
      senderId: 7,
      receiverId: 99,
      time: 1700000001000,
      text: '在的',
    ),
  ];

  @override
  Future<List<NeteasePrivateMessage>> fetchPrivateHistory({
    required int userId,
    int limit = 30,
    int before = 0,
  }) async => history.where((m) => before == 0 || m.time < before).toList();

  @override
  Future<NeteasePrivateMessage> sendPrivateText({
    required int targetUserId,
    required String text,
  }) async {
    if (failNextPrivateSend) {
      failNextPrivateSend = false;
      throw const ApiException(code: 400, message: '对方仅接收关注人的私信');
    }
    sentTexts.add({'targetUserId': targetUserId, 'text': text});
    return NeteasePrivateMessage(
      id: 'srv_${sentTexts.length}',
      senderId: 7,
      receiverId: targetUserId,
      time: DateTime.now().millisecondsSinceEpoch,
      text: text,
    );
  }

  @override
  Future<NeteaseUserDetail> fetchUserDetail(int userId) async =>
      NeteaseUserDetail(
        userId: userId,
        nickname: '路人甲',
        signature: '这个人很懒',
        follows: 3,
        followeds: 9,
        followed: followedUser,
      );

  @override
  Future<void> followUser(int userId, {required bool follow}) async {
    followCalls.add((userId, follow));
    followedUser = follow;
  }

  @override
  Future<List<NeteasePlaylist>> fetchPublicUserPlaylists(int userId) async =>
      const [
        NeteasePlaylist(id: 501, name: '公开歌单A', userId: 88, trackCount: 12),
      ];

  @override
  Future<List<MediaTrack>> fetchUserPlayRecord({
    required int userId,
    int type = 1,
  }) async => const [MediaTrack(songId: 1, title: '常听歌', artist: '歌手', cover: '')];

  @override
  Future<List<NeteaseUser>> fetchUserFollows({
    required int userId,
    int limit = 30,
    int offset = 0,
  }) async => const [
    NeteaseUser(userId: 201, nickname: '关注对象'),
  ];

  @override
  Future<List<NeteaseUser>> fetchUserFolloweds({
    required int userId,
    int limit = 30,
    int offset = 0,
  }) async => const [
    NeteaseUser(userId: 202, nickname: '粉丝对象'),
  ];

  @override
  Future<List<NeteaseAlbumCard>> fetchSubscribedAlbums({
    int limit = 100,
    int offset = 0,
  }) async => followedAlbum
      ? [const NeteaseAlbumCard(id: 55, name: '范特西', artistName: '周杰伦')]
      : const [];

  @override
  Future<void> subscribeAlbum(int albumId, {required bool subscribe}) async {
    albumSubCalls.add((albumId, subscribe));
    followedAlbum = subscribe;
  }

  @override
  Future<NeteaseAlbumDetail> fetchAlbumDetail(int albumId) async =>
      const NeteaseAlbumDetail(
        album: NeteaseAlbumCard(id: 55, name: '范特西', artistName: '周杰伦'),
        tracks: [MediaTrack(songId: 10, title: '晴天', artist: '周杰伦', cover: '')],
      );

  List<NeteaseComment> comments = const [
    NeteaseComment(
      commentId: 501,
      content: '我的评论',
      userId: 7,
      nickname: '我自己',
    ),
    NeteaseComment(
      commentId: 502,
      content: '别人的评论',
      userId: 88,
      nickname: '网友乙',
      replyCount: 2,
    ),
  ];

  @override
  Future<List<NeteaseComment>> fetchComments({
    required CommentResourceType type,
    required int resourceId,
    int page = 1,
    int pageSize = 20,
    int? sortType,
    String? cursor,
  }) async {
    lastSortType = sortType;
    lastCursor = cursor;
    return comments;
  }

  @override
  Future<void> deleteComment({
    required CommentResourceType type,
    required int resourceId,
    required int commentId,
  }) async {
    deletedCommentIds.add(commentId);
    comments = comments.where((c) => c.commentId != commentId).toList();
  }

  @override
  Future<NeteaseCommentFloor> fetchCommentFloor({
    required CommentResourceType type,
    required int resourceId,
    required int parentCommentId,
    int time = -1,
    int limit = 20,
  }) async => const NeteaseCommentFloor(
    comments: [
      NeteaseComment(commentId: 601, content: '楼中楼回复内容', nickname: '路人'),
    ],
    hasMore: false,
    cursor: -1,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NeteaseClient baseClient;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    baseClient = await NeteaseClient.create(prefs);
  });

  Uint8List ecbDecryptHex(String hex) {
    final clean = hex.toUpperCase();
    final bytes = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    final cipher = ECBBlockCipher(AESEngine())
      ..init(false, KeyParameter(utf8.encode('e82ckenh8dichen8')));
    final out = Uint8List(bytes.length);
    for (var offset = 0; offset < bytes.length; offset += 16) {
      cipher.processBlock(bytes, offset, out, offset);
    }
    final pad = out.last;
    return out.sublist(0, out.length - pad);
  }

  group('eapi encryption & message models', () {
    test('eapi encrypts signed payload with uppercase hex AES-ECB', () {
      final encrypted = NeteaseCrypto.eapi('/api/msg/private/send', {
        'type': 'text',
        'msg': 'hello',
        'userIds': '[99]',
      });
      final hex = encrypted['params']!;
      expect(hex, matches(RegExp(r'^[0-9A-F]+$')));
      expect(hex.length % 32, 0);

      final decoded = utf8.decode(ecbDecryptHex(hex));
      final parts = decoded.split('-36cd479b6b5-');
      expect(parts.length, 3);
      expect(parts[0], '/api/msg/private/send');
      final body = jsonDecode(parts[1]) as Map<String, dynamic>;
      expect(body['msg'], 'hello');
      final expectedMd5 = crypto.md5
          .convert(
            utf8.encode('nobody/api/msg/private/senduse${parts[1]}md5forencrypt'),
          )
          .toString();
      expect(parts[2], expectedMd5);
    });

    test('decryptEapiHex decodes an AES-ECB hex response body', () {
      const plain = '{"code":200,"msg":"ok"}';
      final data = utf8.encode(plain);
      final pad = 16 - data.length % 16;
      final padded = Uint8List(data.length + pad)
        ..setRange(0, data.length, data)
        ..fillRange(data.length, data.length + pad, pad);
      final cipher = ECBBlockCipher(AESEngine())
        ..init(true, KeyParameter(utf8.encode('e82ckenh8dichen8')));
      final out = Uint8List(padded.length);
      for (var offset = 0; offset < padded.length; offset += 16) {
        cipher.processBlock(padded, offset, out, offset);
      }
      final hex = out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      final decoded = NeteaseCrypto.decryptEapiHex(hex);
      expect(decoded['code'], 200);
      expect(decoded['msg'], 'ok');
    });

    test('parses text, song card and raw fallback private messages', () {
      final text = NeteasePrivateMessage.fromJson({
        'msgId': '1',
        'fromUser': {'userId': 99},
        'toUser': {'userId': 7},
        'time': 100,
        'content': '{"msg":"你好呀"}',
      });
      expect(text.text, '你好呀');
      expect(text.isMine(99), isTrue);
      expect(text.isMine(7), isFalse);

      final song = NeteasePrivateMessage.fromJson({
        'id': '2',
        'fromUserId': 99,
        'time': 200,
        'content': jsonEncode({
          'msg': '送你一首',
          'song': {
            'id': 77,
            'name': '夜曲',
            'ar': [
              {'name': '周杰伦'},
            ],
          },
        }),
      });
      expect(song.song?.songId, 77);
      expect(song.song?.artist, '周杰伦');
      expect(song.summary, contains('夜曲'));

      final fallback = NeteasePrivateMessage.fromJson({
        'id': '3',
        'userId': 99,
        'time': 300,
        'content': '裸文本内容',
      });
      expect(fallback.text, '裸文本内容');
    });

    test('parses inbox sessions pairing privateUser and msgs', () {
      final sessions = NeteasePrivateSession.listFromResponse({
        'code': 200,
        'privateUser': [
          {'userId': 99, 'nickname': '好友甲', 'avatarUrl': ''},
          {'userId': 100, 'nickname': '好友乙'},
        ],
        'msgs': [
          {
            'userId': 99,
            'fromUser': {'userId': 99, 'nickname': '好友甲'},
            'time': 2000,
            'content': '{"msg":"第二条消息"}',
          },
        ],
      });
      expect(sessions.first.user.userId, 99);
      expect(sessions.first.lastMessage?.text, '第二条消息');
      expect(sessions.length, 2);
    });

    test('parsePlaylistId handles URLs, share paths and raw ids', () {
      expect(parsePlaylistId('https://music.163.com/playlist?id=123456'), 123456);
      expect(parsePlaylistId('http://music.163.com/#/playlist?id=98765'), 98765);
      expect(parsePlaylistId('https://music.163.com/playlist/555'), 555);
      expect(parsePlaylistId('  24680 '), 24680);
      expect(parsePlaylistId('不是歌单'), isNull);
    });
  });

  group('repository batch-1 calls', () {
    test('sendPrivateText and sendPrivateSong use eapi send endpoint', () async {
      final client = _FakeClient(baseClient.cookies)
        ..nextResponse = {'code': 200, 'msgId': 77};
      final repo = NeteaseRepository(client);
      final sent = await repo.sendPrivateText(targetUserId: 99, text: ' 在吗 ');
      expect(sent.id, '77');
      expect(client.eapiCalls.single, '/api/msg/private/send');
      expect(client.payloads.single['type'], 'text');
      expect(client.payloads.single['msg'], '在吗');
      expect(client.payloads.single['userIds'], '[99]');

      await repo.sendPrivateSong(targetUserId: 99, songId: 42);
      expect(client.payloads.last['type'], 'song');
      expect(client.payloads.last['id'], 42);
      expect(client.weapiCalls, isEmpty);
    });

    test('fetchUserFolloweds uses eapi while follows use weapi', () async {
      final client = _FakeClient(baseClient.cookies)
        ..nextResponse = {
          'code': 200,
          'followeds': [
            {'userId': 1, 'nickname': '粉'},
          ],
        };
      final repo = NeteaseRepository(client);
      final fans = await repo.fetchUserFolloweds(userId: 7);
      expect(fans.single.nickname, '粉');
      expect(client.eapiCalls.single, '/api/user/getfolloweds/7');

      client.nextResponse = {
        'code': 200,
        'follows': [
          {'userId': 2, 'nickname': '关'},
        ],
      };
      final follows = await repo.fetchUserFollows(userId: 7);
      expect(follows.single.nickname, '关');
      expect(client.weapiCalls.single, '/user/getfollows/7');
    });

    test('fetchComments sortType routes to v2 eapi feed', () async {
      final client = _FakeClient(baseClient.cookies)
        ..nextResponse = {
          'code': 200,
          'data': {
            'comments': [
              {'commentId': 5, 'content': '热门评论', 'user': {'userId': 3}},
            ],
          },
        };
      final repo = NeteaseRepository(client);
      final list = await repo.fetchComments(
        type: CommentResourceType.song,
        resourceId: 42,
        sortType: 2,
        page: 2,
      );
      expect(list.single.content, '热门评论');
      expect(client.eapiCalls.single, '/api/v2/resource/comments');
      expect(client.payloads.single['sortType'], 2);
      expect(client.payloads.single['cursor'], 'normalHot#20');
    });
  });

  group('private messages UI', () {
    Future<Widget> wrap(
      Widget home, {
      required _FakeBatchRepo repo,
      int? myUserId = 7,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      return ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          neteaseClientProvider.overrideWithValue(baseClient),
          neteaseRepositoryProvider.overrideWithValue(repo),
          neteaseAuthProvider.overrideWith(() => _FakeAuth(myUserId)),
          playerStateProvider.overrideWith(_IdlePlayer.new),
          playbackPositionProvider.overrideWithValue(
            const AsyncValue.data(Duration.zero),
          ),
        ],
        child: MaterialApp(home: home),
      );
    }

    testWidgets('PrivateMessagesPage renders inbox sessions', (tester) async {
      final repo = _FakeBatchRepo(baseClient);
      await tester.pumpWidget(
        await wrap(const PrivateMessagesPage(), repo: repo),
      );
      await tester.pumpAndSettle();
      expect(find.text('好友小明'), findsOneWidget);
      expect(find.text('今晚听歌了吗'), findsOneWidget);
    });

    testWidgets('ChatPage sends text and rolls back failed optimistic bubble', (
      tester,
    ) async {
      final repo = _FakeBatchRepo(baseClient);
      await tester.pumpWidget(
        await wrap(
          const ChatPage(peerUserId: 99, peerName: '好友小明'),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('在吗'), findsOneWidget);
      expect(find.text('在的'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '第一条测试');
      await tester.tap(find.byTooltip('发送私信'));
      await tester.pumpAndSettle();
      expect(repo.sentTexts.single['text'], '第一条测试');
      expect(find.text('第一条测试'), findsOneWidget);

      repo.failNextPrivateSend = true;
      await tester.enterText(find.byType(TextField), '发不出去的消息');
      await tester.tap(find.byTooltip('发送私信'));
      await tester.pumpAndSettle();
      expect(find.text('对方仅接收关注人的私信'), findsOneWidget);
      // Only the TextField draft remains; the optimistic bubble was removed.
      expect(find.text('发不出去的消息'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('social graph & album subscribe UI', () {
    Future<Widget> wrap(
      Widget home, {
      required _FakeBatchRepo repo,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      return ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          neteaseClientProvider.overrideWithValue(baseClient),
          neteaseRepositoryProvider.overrideWithValue(repo),
          neteaseAuthProvider.overrideWith(() => _FakeAuth(7)),
          playerStateProvider.overrideWith(_IdlePlayer.new),
          playbackPositionProvider.overrideWithValue(
            const AsyncValue.data(Duration.zero),
          ),
        ],
        child: MaterialApp(home: home),
      );
    }

    testWidgets('UserProfilePage follows user and opens chat', (tester) async {
      final repo = _FakeBatchRepo(baseClient);
      await tester.pumpWidget(
        await wrap(
          const UserProfilePage(userId: 88, nickname: '路人甲'),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('公开歌单A'), findsOneWidget);
      expect(find.text('已关注'), findsNothing);

      await tester.tap(find.text('关注'));
      await tester.pumpAndSettle();
      expect(repo.followCalls.single, (88, true));
      expect(find.widgetWithText(OutlinedButton, '已关注'), findsOneWidget);

      await tester.tap(find.text('发私信'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatPage), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('FollowListPage shows followers or follows', (tester) async {
      final repo = _FakeBatchRepo(baseClient);
      await tester.pumpWidget(
        await wrap(
          const FollowListPage(
            key: ValueKey('fans'),
            userId: 7,
            followers: true,
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('粉丝对象'), findsOneWidget);

      await tester.pumpWidget(
        await wrap(
          const FollowListPage(
            key: ValueKey('follows'),
            userId: 7,
            followers: false,
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('关注对象'), findsOneWidget);
    });

    testWidgets('AlbumPage toggles album subscribe button', (tester) async {
      final repo = _FakeBatchRepo(baseClient);
      await tester.pumpWidget(
        await wrap(
          const AlbumPage(albumId: 55, albumName: '范特西'),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('收藏专辑'), findsOneWidget);

      await tester.tap(find.byTooltip('收藏专辑'));
      await tester.pumpAndSettle();
      expect(repo.albumSubCalls.single, (55, true));
      expect(find.byTooltip('取消收藏专辑'), findsOneWidget);
    });
  });

  group('comments management & playlist search', () {
    testWidgets('CommentsPage deletes own comment, loads floor and sorts', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _FakeBatchRepo(baseClient);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseClientProvider.overrideWithValue(baseClient),
            neteaseRepositoryProvider.overrideWithValue(repo),
            neteaseAuthProvider.overrideWith(() => _FakeAuth(7)),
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

      expect(find.text('我的评论'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);
      expect(find.text('私信'), findsOneWidget);
      expect(find.text('展开回复（2）'), findsOneWidget);

      await tester.tap(find.text('展开回复（2）'));
      await tester.pumpAndSettle();
      expect(find.textContaining('楼中楼回复内容'), findsOneWidget);

      await tester.ensureVisible(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '删除'));
      await tester.pumpAndSettle();
      expect(repo.deletedCommentIds, [501]);
      expect(find.text('我的评论'), findsNothing);

      await tester.tap(find.text('最热'));
      await tester.pumpAndSettle();
      expect(repo.lastSortType, 2);
    });

    testWidgets('PlaylistDetailPage filters tracks via in-playlist search', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final localRepo = LocalPlaylistRepository(prefs);
      final createdList = await localRepo.create('测试本地歌单');
      final created = createdList.last;
      await localRepo.addTracks(created.id, const [
        MediaTrack(songId: 1, title: '夜曲', artist: '周杰伦', cover: ''),
        MediaTrack(songId: 2, title: '晴天', artist: '周杰伦', cover: ''),
      ]);

      final repo = _FakeBatchRepo(baseClient);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseClientProvider.overrideWithValue(baseClient),
            neteaseRepositoryProvider.overrideWithValue(repo),
            neteaseAuthProvider.overrideWith(() => _FakeAuth(7)),
            playerStateProvider.overrideWith(_IdlePlayer.new),
            playbackPositionProvider.overrideWithValue(
              const AsyncValue.data(Duration.zero),
            ),
          ],
          child: MaterialApp(
            home: PlaylistDetailPage(
              playlist: PlaylistRef(
                source: PlaylistSource.local,
                id: created.id,
                title: '测试本地歌单',
                count: 2,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('夜曲'), findsOneWidget);
      expect(find.text('晴天'), findsOneWidget);

      await tester.tap(find.byTooltip('歌单更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('歌单内搜索'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '夜曲');
      await tester.pump();
      // One in the search field, one in the filtered track list.
      expect(find.text('夜曲'), findsNWidgets(2));
      expect(find.text('晴天'), findsNothing);
      expect(find.textContaining('筛选出 1 首'), findsOneWidget);
    });
  });
}
