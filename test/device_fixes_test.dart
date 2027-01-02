import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:wmusic/core/api/netease_client.dart';
import 'package:wmusic/core/api/netease_cookie_store.dart';
import 'package:wmusic/core/models/media_track.dart';
import 'package:wmusic/core/models/netease_discovery.dart';
import 'package:wmusic/core/models/netease_event.dart';
import 'package:wmusic/core/models/netease_message.dart';
import 'package:wmusic/core/models/netease_notice.dart';
import 'package:wmusic/core/models/netease_quality.dart';
import 'package:wmusic/core/utils/image_url.dart';
import 'package:wmusic/data/repositories/netease_repository.dart';
import 'package:wmusic/features/library/downloads_tab.dart';
import 'package:wmusic/widgets/cover_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingClient extends NeteaseClient {
  _RecordingClient(super.cookies);

  final List<String> weapiCalls = [];
  final List<String> eapiCalls = [];
  final List<Map<String, Object?>> payloads = [];
  Map<String, dynamic> nextResponse = const {'code': 200};

  @override
  bool get isLoggedIn => true;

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

Future<_RecordingClient> _client() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return _RecordingClient(await NeteaseCookieStore.load(prefs));
}

/// Client whose responses are scripted per path, one queued reply per call,
/// so transport fallbacks can be exercised in order.
class _ScriptedClient extends NeteaseClient {
  _ScriptedClient(super.cookies);

  final List<String> calls = [];
  final Map<String, List<Map<String, dynamic>>> _queue = {};

  void enqueue(String path, Map<String, dynamic> response) =>
      _queue.putIfAbsent(path, () => []).add(response);

  Future<Map<String, dynamic>> _reply(String path) async {
    calls.add(path);
    final queue = _queue[path];
    if (queue == null || queue.isEmpty) return {'code': 404};
    return queue.removeAt(0);
  }

  @override
  Future<Map<String, dynamic>> request(
    String path, {
    Map<String, Object?> data = const {},
    bool requireLogin = false,
    bool includeAccount = true,
  }) => _reply(path);

  @override
  Future<Map<String, dynamic>> requestEapi(
    String path, {
    Map<String, Object?> data = const {},
    bool requireLogin = false,
    bool includeAccount = true,
  }) => _reply(path);
}

Future<_ScriptedClient> _scriptedClient() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return _ScriptedClient(await NeteaseCookieStore.load(prefs));
}

void main() {
  group('Daily recommendations', () {
    test('songs use the weapi discovery route with an empty payload', () async {
      final client = await _client();
      client.nextResponse = {
        'code': 200,
        'data': {
          'dailySongs': [
            {
              'id': 101,
              'name': '每日歌',
              'ar': [
                {'id': 1, 'name': '歌手'},
              ],
              'al': {'id': 2, 'name': '专辑', 'picUrl': 'http://img'},
              'dt': 180000,
            },
          ],
        },
      };
      final repo = NeteaseRepository(client);
      final tracks = await repo.fetchDailyRecommendSongs();

      expect(client.weapiCalls.single, '/v3/discovery/recommend/songs');
      expect(client.payloads.single, isEmpty);
      expect(tracks.single.songId, 101);
      expect(tracks.single.title, '每日歌');
      expect(tracks.single.artist, '歌手');
    });

    test('playlists use the v1 discovery route and accept nested data', () async {
      final client = await _client();
      client.nextResponse = {
        'code': 200,
        'recommend': [
          {'id': 5, 'name': '每日歌单', 'trackCount': 3, 'picUrl': 'http://c'},
        ],
      };
      final repo = NeteaseRepository(client);
      final list = await repo.fetchDailyRecommendPlaylists();

      expect(client.weapiCalls.single, '/v1/discovery/recommend/resource');
      expect(client.payloads.single, isEmpty);
      expect(list.single.id, 5);
      expect(list.single.name, '每日歌单');

      client.nextResponse = {
        'code': 200,
        'data': {
          'recommend': [
            {'id': 6, 'name': '嵌套歌单'},
          ],
        },
      };
      final nested = await repo.fetchDailyRecommendPlaylists();
      expect(nested.single.name, '嵌套歌单');
    });
  });

  group('Event comments', () {
    test('parses threadId from info.commentThread and author fallback', () {
      final event = NeteaseEvent.fromJson({
        'id': 37982331004,
        'type': 18,
        'user': {'userId': 599663130, 'nickname': '我'},
        'info': {
          'commentThread': {
            'id': 'A_EV_2_37982331004_599663130',
            'commentCount': 3,
            'likedCount': 5,
          },
        },
        'json': jsonEncode({'msg': '分享'}),
      });
      expect(event.threadId, 'A_EV_2_37982331004_599663130');
      expect(event.effectiveThreadId, 'A_EV_2_37982331004_599663130');

      final fallback = NeteaseEvent.fromJson({
        'id': 12,
        'type': 17,
        'user': {'userId': 3, 'nickname': 'A'},
      });
      expect(fallback.effectiveThreadId, 'A_EV_2_12_3');
    });

    test('fetchComments uses the supplied threadId override', () async {
      final client = await _client();
      client.nextResponse = {
        'code': 200,
        'comments': [
          {
            'commentId': 1,
            'content': '动态评论',
            'user': {'userId': 9, 'nickname': '网友'},
          },
        ],
      };
      final repo = NeteaseRepository(client);
      final list = await repo.fetchComments(
        type: CommentResourceType.event,
        resourceId: 77,
        threadId: 'A_EV_2_77_5',
      );

      expect(client.weapiCalls.single, '/v1/resource/comments/A_EV_2_77_5');
      expect(client.payloads.single['threadId'], 'A_EV_2_77_5');
      expect(list.single.content, '动态评论');
    });
  });

  group('Playback URL', () {
    test('fetchSongUrl prefers the eapi player url route', () async {
      final client = await _client();
      client.nextResponse = {
        'code': 200,
        'data': [
          {
            'url': 'http://m10.music.126.net/a.mp3',
            'level': 'exhigh',
          },
        ],
      };
      final repo = NeteaseRepository(client);
      final result = await repo.fetchSongUrl(
        123,
        quality: NeteaseQuality.lossless,
      );

      expect(client.eapiCalls.single, '/api/song/enhance/player/url/v1');
      expect(client.weapiCalls, isEmpty);
      expect(client.payloads.single['ids'], '["123"]');
      expect(client.payloads.single['level'], 'lossless');
      expect(client.payloads.single['encodeType'], 'flac');
      expect(result!.url, 'https://m10.music.126.net/a.mp3');
      expect(result.level, NeteaseQuality.exhigh);
    });

    test('fetchSongUrl falls back to weapi when eapi is risk-controlled', () async {
      final client = await _scriptedClient();
      client.enqueue('/api/song/enhance/player/url/v1', {
        'code': -460,
        'message': '检测到您的网络环境存在风险，请稍后再试',
      });
      client.enqueue('/song/enhance/player/url/v1', {
        'code': 200,
        'data': [
          {'url': 'http://m7.music.126.net/e.mp3', 'level': 'standard'},
        ],
      });
      final repo = NeteaseRepository(client);
      final result = await repo.fetchSongUrl(7);

      expect(client.calls, [
        '/api/song/enhance/player/url/v1',
        '/song/enhance/player/url/v1',
      ]);
      expect(result!.url, 'https://m7.music.126.net/e.mp3');
      expect(result.level, NeteaseQuality.standard);
    });

    test('fetchSongUrl falls through empty data to the legacy route', () async {
      final client = await _scriptedClient();
      client.enqueue('/api/song/enhance/player/url/v1', {
        'code': 200,
        'data': [
          {'url': null},
        ],
      });
      client.enqueue('/song/enhance/player/url/v1', {'code': -460});
      client.enqueue('/song/enhance/player/url', {
        'code': 200,
        'data': [
          {'url': 'http://m8.music.126.net/l.mp3', 'level': 'exhigh'},
        ],
      });
      final repo = NeteaseRepository(client);
      final result = await repo.fetchSongUrl(8);

      expect(client.calls, [
        '/api/song/enhance/player/url/v1',
        '/song/enhance/player/url/v1',
        '/song/enhance/player/url',
      ]);
      expect(result!.url, 'https://m8.music.126.net/l.mp3');
    });

    test('fetchSongUrl returns null instead of throwing when all routes fail', () async {
      final client = await _scriptedClient();
      client.enqueue('/api/song/enhance/player/url/v1', {'code': -460});
      client.enqueue('/song/enhance/player/url/v1', {'code': -2});
      client.enqueue('/song/enhance/player/url', {
        'code': 200,
        'data': [
          {'url': ''},
        ],
      });
      final repo = NeteaseRepository(client);

      expect(await repo.fetchSongUrl(9), isNull);
    });

    test('eapi desktop fingerprint: UA, header and cookie agree', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cookies = await NeteaseCookieStore.load(prefs);
      final now = 1700000000000;

      final header = NeteaseClient.buildEapiHeader(cookies, now: now);
      // A stable, non-empty device identity is required by the eapi risk
      // control (kumone#236); a constant or empty value trips -460.
      expect(header['deviceId'], isNotEmpty);
      expect(header['deviceId'], matches(RegExp(r'^[0-9A-F]{52}$')));
      expect(header['os'], 'pc');
      expect(header['appver'], NeteaseClient.eapiAppVersion);
      expect(header['osver'], NeteaseClient.eapiOsVersion);
      // UA names the same Windows desktop version as the header.
      expect(NeteaseClient.eapiUserAgent, contains(NeteaseClient.eapiAppVersion));
      expect(NeteaseClient.eapiUserAgent, contains('Windows'));
      expect(NeteaseClient.eapiUserAgent, isNot(contains('iPhone')));
      // The persisted jar cookies already describe the same desktop.
      expect(cookies['os'], 'pc');
      expect(cookies['appver'], NeteaseClient.eapiAppVersion);
      expect(cookies['osver'], NeteaseClient.eapiOsVersion);
      // Account fields are omitted when includeAccount is false.
      final anonHeader = NeteaseClient.buildEapiHeader(
        cookies,
        now: now,
        includeAccount: false,
      );
      expect(anonHeader.containsKey('MUSIC_U'), isFalse);
      expect(anonHeader.containsKey('NMTID'), isFalse);
    });
  });

  group('Image CDN headers', () {
    test('browser User-Agent and Referer are provided', () {
      expect(ImageUrl.headers['User-Agent'], contains('Chrome'));
      expect(ImageUrl.headers['User-Agent'], isNot(contains('Dart')));
      expect(ImageUrl.headers['Referer'], 'https://music.163.com');
    });

    testWidgets('CoverImage forwards headers to CachedNetworkImage', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CoverImage(url: 'http://p1.music.126.net/a.jpg', size: 56),
          ),
        ),
      );
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.httpHeaders, ImageUrl.headers);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Private messages', () {
    test('parses real history rows whose payload lives in msg', () {
      final message = NeteasePrivateMessage.fromJson({
        'id': 358245385249,
        'fromUser': {'userId': 609105586, 'nickname': 'SaNsll5'},
        'toUser': {'userId': 599663130, 'nickname': 'non_h'},
        'time': 1792931204417,
        'msg': jsonEncode({
          'msg': '我讨厌这个世界的规则',
          'pushMsg': '我讨厌这个世界的规则',
          'type': 23,
          'generalMsg': {
            'title': '专辑名',
            'subTitle': 'Sansssss',
            'cover': 'http://cover',
            'resId': -1,
          },
        }),
      });

      expect(message.id, '358245385249');
      expect(message.text, '我讨厌这个世界的规则');
      expect(message.senderId, 609105586);
      expect(message.receiverId, 599663130);
      expect(message.isMine(599663130), isFalse);
      expect(message.rawType, '23');
    });

    test('parses real inbox sessions with peer, preview and unread count', () {
      final sessions = NeteasePrivateSession.listFromResponse({
        'code': 200,
        'msgs': [
          {
            'user': {
              'id': 98985071166,
              'fromUserId': 609105586,
              'toUserId': 599663130,
              'lastMsgTime': 1792931204417,
              'newMsgCount': 1,
              'msgCount': 34,
            },
            'fromUser': {
              'userId': 609105586,
              'nickname': 'SaNsll5',
              'avatarUrl': 'http://avatar',
            },
            'toUser': {
              'userId': 599663130,
              'nickname': 'non_h',
              'avatarUrl': 'http://me',
            },
            'lastMsg': jsonEncode({'msg': '我讨厌这个世界的规则', 'type': 23}),
            'lastMsgTime': 1792931204417,
            'newMsgCount': 1,
            'lastMsgId': 358245385249,
          },
          {
            'user': {
              'id': 123,
              'fromUserId': 599663130,
              'toUserId': 700,
              'lastMsgTime': 1792931200000,
              'newMsgCount': 0,
            },
            'fromUser': {'userId': 599663130, 'nickname': 'non_h'},
            'toUser': {'userId': 700, 'nickname': '好友乙'},
            'lastMsg': jsonEncode({'msg': '我的回复', 'type': 1}),
            'lastMsgTime': 1792931200000,
            'newMsgCount': 0,
          },
        ],
      }, currentUserId: 599663130);

      expect(sessions, hasLength(2));
      final first = sessions.first;
      expect(first.user.userId, 609105586);
      expect(first.user.nickname, 'SaNsll5');
      expect(first.user.avatarUrl, 'http://avatar');
      expect(first.lastMessage?.text, '我讨厌这个世界的规则');
      expect(first.unreadCount, 1);
      expect(first.lastTime, 1792931204417);

      // When the last message was sent by me the peer is toUser.
      final second = sessions.last;
      expect(second.user.userId, 700);
      expect(second.user.nickname, '好友乙');
      expect(second.lastMessage?.text, '我的回复');
      expect(second.unreadCount, 0);
    });
  });

  group('Notices', () {
    test('parses real notice payload and uses the actor as sender', () {
      final notice = NeteaseNotice.fromJson({
        'id': 119472291495,
        'userId': 599663130,
        'time': 1792926827145,
        'type': 0,
        'notice': jsonEncode({
          'type': 6,
          'user': {
            'userId': 12690129427,
            'nickname': 'kczbckz',
            'avatarUrl': 'https://avatar',
          },
          'comment': {
            'content': '我还真乐意',
            'user': {'userId': 599663130},
            'resourceType': 4,
            'threadId': 'R_SO_4_22699105',
          },
        }),
      });

      expect(notice.id, 119472291495);
      expect(notice.senderId, 12690129427);
      expect(notice.senderName, 'kczbckz');
      expect(notice.senderAvatar, 'https://avatar');
      expect(notice.content, '我还真乐意');
      expect(notice.kind, NeteaseNoticeKind.reply);
      expect(notice.time, 1792926827145);
    });

    test('parses real notice with a friend event track', () {
      final notice = NeteaseNotice.fromJson({
        'id': 2,
        'userId': 599663130,
        'time': 1792900000000,
        'type': 0,
        'notice': jsonEncode({
          'type': 1,
          'user': {'userId': 12137323011, 'nickname': '虚拟202呀'},
          'track': {
            'id': 37982331004,
            'json': jsonEncode({'msg': '雨，又一如既往的下了。'}),
          },
        }),
      });

      expect(notice.kind, NeteaseNoticeKind.other);
      expect(notice.senderId, 12137323011);
      expect(notice.senderName, '虚拟202呀');
      expect(notice.content, '雨，又一如既往的下了。');
      expect(notice.resourceId, 37982331004);
    });
  });

  group('User detail', () {
    test('parses nested data.profile stats', () {
      final detail = NeteaseUserDetail.fromJson({
        'code': 200,
        'data': {
          'profile': {
            'userId': 32953014,
            'nickname': 'binaryify',
            'avatarUrl': 'http://avatar',
            'signature': 'test',
            'follows': 21,
            'followeds': 73,
            'eventCount': 17,
            'followed': true,
          },
        },
      });

      expect(detail.userId, 32953014);
      expect(detail.nickname, 'binaryify');
      expect(detail.avatarUrl, 'http://avatar');
      expect(detail.follows, 21);
      expect(detail.followeds, 73);
      expect(detail.eventCount, 17);
      expect(detail.followed, isTrue);
    });
  });

  group('Local media removal', () {
    test('downloaded scan ignores files outside the NetEase library', () async {
      final tempDir = await Directory.systemTemp.createTemp('fp_dl_scan');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      await File('${tempDir.path}/周杰伦 - 夜曲.mp3').writeAsBytes(const [1, 2, 3]);
      await File('${tempDir.path}/本地 - 外网歌曲.mp3').writeAsBytes(
        const [9, 9, 9, 9],
      );

      final result = await scanDownloadedTracks(tempDir.path, const [
        MediaTrack(songId: 77, title: '夜曲', artist: '周杰伦', cover: ''),
      ]);

      expect(result.tracks.single.songId, 77);
      expect(result.tracks.single.localFilePath, endsWith('周杰伦 - 夜曲.mp3'));
      expect(result.totalBytes, 3);
    });
  });

  group('Follow list', () {
    test('fetchUserFollows reads the `follow` key the web API returns', () async {
      final client = await _client();
      client.nextResponse = {
        'code': 200,
        'follow': [
          {'userId': 111, 'nickname': 'A', 'avatarUrl': 'http://a'},
          {'userId': 222, 'nickname': 'B'},
        ],
      };
      final repo = NeteaseRepository(client);
      final users = await repo.fetchUserFollows(userId: 451505590);
      expect(users.map((u) => u.userId).toList(), [111, 222]);
      expect(users[0].nickname, 'A');
    });

    test('fetchUserFollows still reads legacy `follows`/`users` keys', () async {
      final client = await _client();
      client.nextResponse = {
        'code': 200,
        'follows': [
          {'userId': 1, 'nickname': 'old'},
        ],
      };
      final repo = NeteaseRepository(client);
      final users = await repo.fetchUserFollows(userId: 1);
      expect(users.single.nickname, 'old');
    });
  });
}
