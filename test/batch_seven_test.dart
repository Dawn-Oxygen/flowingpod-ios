import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/api/netease_cookie_store.dart';
import 'package:flowingpod/core/models/listen_together.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_cloud.dart';
import 'package:flowingpod/core/models/netease_event.dart';
import 'package:flowingpod/core/models/netease_user.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/data/services/cloud_upload_service.dart';
import 'package:flowingpod/data/services/event_image_service.dart';
import 'package:flowingpod/features/moments/event_composer_page.dart';
import 'package:flowingpod/features/moments/moments_page.dart';
import 'package:flowingpod/features/profile/listen_together_page.dart';
import 'package:flowingpod/state/listen_together_controller.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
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
  final Map<String, dynamic> responsesByPath = {};

  Map<String, dynamic> _reply(String path) {
    final value = responsesByPath[path];
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return value.cast<String, dynamic>();
    return nextResponse;
  }

  @override
  Future<Map<String, dynamic>> request(
    String path, {
    Map<String, Object?> data = const {},
    bool requireLogin = false,
    bool includeAccount = true,
  }) async {
    weapiCalls.add(path);
    payloads.add(data);
    return _reply(path);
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
    return _reply(path);
  }
}

class _FakeRepo extends NeteaseRepository {
  _FakeRepo(super.client);

  ListenTogetherStatus status = const ListenTogetherStatus();
  ListenTogetherRoomPayload createPayload = const ListenTogetherRoomPayload(
    room: ListenTogetherRoom(roomId: 'room-1', creatorId: '7'),
  );
  ListenTogetherRoomPayload acceptPayload = const ListenTogetherRoomPayload(
    room: ListenTogetherRoom(roomId: 'room-join', creatorId: '9'),
  );
  ListenTogetherPlayback playback = const ListenTogetherPlayback();
  final Map<int, MediaTrack> songDetails = {};
  bool failCreate = false;

  int statusCalls = 0;
  int createCalls = 0;
  final List<Map<String, String>> acceptCalls = [];
  final List<String> endCalls = [];
  final List<Map<String, Object?>> heartbeatCalls = [];
  final List<Map<String, Object?>> commandCalls = [];
  final List<Map<String, Object?>> playlistCalls = [];
  final List<List<int>> songDetailCalls = [];

  @override
  Future<ListenTogetherStatus> fetchListenTogetherStatus() async {
    statusCalls++;
    return status;
  }

  @override
  Future<ListenTogetherRoomPayload> createListenTogetherRoom() async {
    createCalls++;
    if (failCreate) {
      throw const ApiException(code: 400, message: '创建房间失败');
    }
    return createPayload;
  }

  @override
  Future<ListenTogetherRoomPayload> acceptListenTogetherInvitation({
    required String roomId,
    required String inviterId,
  }) async {
    acceptCalls.add({'roomId': roomId, 'inviterId': inviterId});
    return acceptPayload;
  }

  @override
  Future<void> endListenTogetherRoom(String roomId) async {
    endCalls.add(roomId);
  }

  @override
  Future<ListenTogetherPlayback> fetchListenTogetherPlayback(
    String roomId,
  ) async => playback;

  @override
  Future<List<MediaTrack>> fetchSongDetails(List<int> songIds) async {
    songDetailCalls.add(songIds);
    return [
      for (final id in songIds) ?songDetails[id],
    ];
  }

  @override
  Future<int?> sendListenTogetherHeartbeat({
    required String roomId,
    required int songId,
    required bool playing,
    required Duration progress,
  }) async {
    heartbeatCalls.add({
      'roomId': roomId,
      'songId': songId,
      'playing': playing,
      'progress': progress.inMilliseconds,
    });
    return 120;
  }

  @override
  Future<void> reportListenTogetherCommand({
    required String roomId,
    required String commandType,
    required int targetSongId,
    int formerSongId = -1,
    int progressMs = 0,
    bool playing = true,
    int clientSeq = 0,
  }) async {
    commandCalls.add({
      'roomId': roomId,
      'commandType': commandType,
      'targetSongId': targetSongId,
      'formerSongId': formerSongId,
      'progressMs': progressMs,
      'playing': playing,
      'clientSeq': clientSeq,
    });
  }

  @override
  Future<void> reportListenTogetherPlaylist({
    required String roomId,
    required int userId,
    required int version,
    required List<int> songIds,
    List<int>? randomSongIds,
    String commandType = 'REPLACE',
    String playMode = 'ORDER_LOOP',
  }) async {
    playlistCalls.add({
      'roomId': roomId,
      'userId': userId,
      'version': version,
      'songIds': songIds,
      'commandType': commandType,
      'playMode': playMode,
    });
  }

  // --- 动态 / 配图 ---------------------------------------------------------

  NeteaseEventImageToken imageToken = const NeteaseEventImageToken(
    bucket: 'yyimgs',
    docId: 'doc-1',
    objectKey: 'dir/pic.jpg',
    token: 'nos-token',
  );
  NeteaseEventPicture imagePicture = const NeteaseEventPicture(
    originId: '11',
    squareId: '22',
    rectangleId: '33',
    pcSquareId: '44',
    pcRectangleId: '55',
    originJpgId: '66',
    format: 'jpg',
    width: 800,
    height: 600,
  );
  int publishResult = 9001;
  bool failRegister = false;
  final List<Map<String, Object?>> allocCalls = [];
  final List<Map<String, Object?>> registerCalls = [];
  final List<Map<String, Object?>> publishCalls = [];
  List<NeteaseEvent> feedEvents = const [];
  int feedCalls = 0;

  @override
  Future<NeteaseEventImageToken> allocEventImageToken({
    required String filename,
    required String ext,
    required String md5,
    required int length,
  }) async {
    allocCalls.add({
      'filename': filename,
      'ext': ext,
      'md5': md5,
      'length': length,
    });
    return imageToken;
  }

  @override
  Future<NeteaseEventPicture> registerEventImage({
    required String imgId,
    required String format,
  }) async {
    registerCalls.add({'imgId': imgId, 'format': format});
    if (failRegister) {
      throw const ApiException(code: 400, message: '图片登记失败');
    }
    return imagePicture;
  }

  @override
  Future<int> publishEvent({
    required String text,
    List<NeteaseEventPicture> pictures = const [],
    int? songId,
  }) async {
    publishCalls.add({
      'text': text,
      'pictures': pictures,
      'songId': songId,
    });
    return publishResult;
  }

  @override
  Future<List<NeteaseEvent>> fetchFollowEvents({
    int lastTime = -1,
    int pageSize = 20,
  }) async {
    feedCalls++;
    return feedEvents;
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
    uploads.add({'url': url, 'headers': headers, 'bytes': bytes});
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

const _track101 = MediaTrack(
  songId: 101,
  title: '第一首',
  artist: '歌手甲',
  cover: '',
  duration: Duration(minutes: 3),
);
const _track102 = MediaTrack(
  songId: 102,
  title: '第二首',
  artist: '歌手乙',
  cover: '',
  duration: Duration(minutes: 4),
);

class _RecordingPlayer extends PlayerController {
  final List<Map<String, Object?>> playTracksCalls = [];
  final List<Duration> seekCalls = [];
  int playCalls = 0;
  int pauseCalls = 0;

  @override
  PlayerState build() => const PlayerState(
    queue: [_track101, _track102],
    currentIndex: 0,
    playing: true,
    duration: Duration(minutes: 3),
  );

  @override
  Future<void> playTracks(List<MediaTrack> tracks, {int startIndex = 0}) async {
    playTracksCalls.add({'tracks': tracks, 'startIndex': startIndex});
  }

  @override
  Future<void> seek(Duration position) async {
    seekCalls.add(position);
  }

  @override
  Future<void> play() async {
    playCalls++;
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
  }
}

class _IdlePlayer extends PlayerController {
  @override
  PlayerState build() => const PlayerState(
    queue: [_track101, _track102],
    currentIndex: 0,
    playing: true,
    duration: Duration(minutes: 3),
  );
}

class _ComposerHost extends StatefulWidget {
  const _ComposerHost();

  @override
  State<_ComposerHost> createState() => _ComposerHostState();
}

class _ComposerHostState extends State<_ComposerHost> {
  bool? _result;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: () async {
              final result = await Navigator.of(context).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (_) => const EventComposerPage(),
                ),
              );
              if (mounted) setState(() => _result = result);
            },
            child: const Text('打开发布动态'),
          ),
          Text('结果：$_result'),
        ],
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
  List<Override> extra = const [],
}) => ProviderScope(
  overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    neteaseClientProvider.overrideWithValue(client),
    neteaseRepositoryProvider.overrideWithValue(repo),
    neteaseAuthProvider.overrideWith(auth ?? () => _FakeAuth(null)),
    playerStateProvider.overrideWith(_IdlePlayer.new),
    playbackPositionProvider.overrideWithValue(
      const AsyncValue.data(Duration(seconds: 2)),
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
  });

  Future<_RecordingClient> recordingClient() async =>
      _RecordingClient(await NeteaseCookieStore.load(prefs));

  group('一起听 models', () {
    test('invitation parses share links and roomId:inviterId', () {
      final link = ListenTogetherInvitation.tryParse(
        'https://st.music.163.com/listen-together/share/?songId=1&roomId=abc&inviterId=42',
      );
      expect(link!.roomId, 'abc');
      expect(link.inviterId, '42');
      expect(
        link.shareUrl,
        'https://st.music.163.com/listen-together/share/?roomId=abc&inviterId=42',
      );

      final multi = ListenTogetherInvitation.tryParse(
        'https://st.music.163.com/listen-together/multishare/index.html?roomId=r1&inviterUid=88',
      );
      expect(multi!.inviterId, '88');

      final pair = ListenTogetherInvitation.tryParse('room_x:12345');
      expect(pair!.roomId, 'room_x');
      expect(pair.inviterId, '12345');

      expect(ListenTogetherInvitation.tryParse('not an invite'), isNull);
      expect(ListenTogetherInvitation.tryParse(''), isNull);
    });

    test('status and room payload parse room members', () {
      final status = ListenTogetherStatus.fromJson({
        'code': 200,
        'data': {
          'inRoom': true,
          'roomInfo': {
            'roomId': 'r1',
            'creatorId': 7,
            'roomUsers': [
              {'userId': 7, 'nickname': '我', 'avatarUrl': 'a'},
              {'userId': '8', 'nickname': '好友'},
            ],
          },
        },
      });
      expect(status.inRoom, isTrue);
      expect(status.room!.roomId, 'r1');
      expect(status.room!.creatorId, '7');
      expect(status.room!.users.map((u) => u.userId), ['7', '8']);
      expect(status.room!.isCreator('7'), isTrue);

      final empty = ListenTogetherStatus.fromJson({
        'code': 200,
        'data': {'inRoom': false},
      });
      expect(empty.inRoom, isFalse);

      final payload = ListenTogetherRoomPayload.fromJson({
        'code': 200,
        'data': {
          'type': 'room',
          'hintText': '已创建',
          'roomInfo': {'roomId': 'r2', 'creatorId': '7'},
        },
      });
      expect(payload.room!.roomId, 'r2');
      expect(payload.hintText, '已创建');

      final check = ListenTogetherRoomCheck.fromJson({
        'code': 200,
        'data': {'joinable': true, 'status': 'OPEN'},
      });
      expect(check.joinable, isTrue);
      expect(check.status, 'OPEN');
    });

    test('playback parses playlist snapshot and play command', () {
      final playback = ListenTogetherPlayback.fromJson({
        'code': 200,
        'data': {
          'playlist': {
            'displayList': {
              'result': [101, '102'],
            },
            'randomList': {
              'result': ['102', '101'],
            },
            'playMode': 'RANDOM',
            'version': [
              {'userId': 7, 'version': 3},
            ],
          },
          'playCommand': {
            'userId': 9,
            'commandType': 'GOTO',
            'formerSongId': '101',
            'targetSongId': '102',
            'progress': '1500',
            'playStatus': 'PLAY',
            'clientSeq': 2,
            'serverSeq': 5,
          },
        },
      });
      final snapshot = playback.playlist!;
      expect(snapshot.displaySongIds, [101, 102]);
      expect(snapshot.randomSongIds, [102, 101]);
      expect(snapshot.playbackSongIds, [102, 101]);
      expect(snapshot.isRandomMode, isTrue);
      expect(snapshot.versions.single.version, 3);

      final command = playback.playCommand!;
      expect(command.userId, '9');
      expect(command.targetSongNumericId, 102);
      expect(command.progressMs, 1500);
      expect(command.serverSeq, 5);
      expect(command.shouldPlay, isTrue);

      const pause = ListenTogetherPlayCommand(commandType: 'PAUSE');
      expect(pause.shouldPlay, isFalse);
      expect(pause.targetSongNumericId, isNull);
      const progress = ListenTogetherPlayCommand(
        commandType: 'PROGRESS',
        playStatus: 'PAUSE',
      );
      expect(progress.shouldPlay, isFalse);
    });
  });

  group('一起听 repository', () {
    test('room lifecycle endpoints and payloads', () async {
      final client = await recordingClient();
      final repo = NeteaseRepository(client);

      client.nextResponse = {
        'code': 200,
        'data': {
          'inRoom': true,
          'roomInfo': {'roomId': 'r1', 'creatorId': 7},
        },
      };
      final status = await repo.fetchListenTogetherStatus();
      expect(client.weapiCalls.single, '/listen/together/status/get');
      expect(status.inRoom, isTrue);

      client.nextResponse = {
        'code': 200,
        'data': {
          'roomInfo': {'roomId': 'r2', 'creatorId': 7},
        },
      };
      final created = await repo.createListenTogetherRoom();
      expect(client.eapiCalls.last, '/api/listen/together/room/create');
      expect(client.payloads.last['refer'], 'songplay_more');
      expect(created.room!.roomId, 'r2');

      client.nextResponse = {
        'code': 200,
        'data': {'joinable': true},
      };
      final check = await repo.checkListenTogetherRoom('r2');
      expect(client.eapiCalls.last, '/api/listen/together/room/check');
      expect(client.payloads.last['roomId'], 'r2');
      expect(check.joinable, isTrue);

      client.nextResponse = {
        'code': 200,
        'data': {
          'roomInfo': {'roomId': 'r3', 'creatorId': 9},
        },
      };
      final joined = await repo.acceptListenTogetherInvitation(
        roomId: 'r3',
        inviterId: '9',
      );
      expect(
        client.eapiCalls.last,
        '/api/listen/together/play/invitation/accept',
      );
      expect(client.payloads.last['refer'], 'inbox_invite');
      expect(client.payloads.last['roomId'], 'r3');
      expect(client.payloads.last['inviterId'], '9');
      expect(joined.room!.roomId, 'r3');

      client.nextResponse = {
        'code': 200,
        'data': {'success': true},
      };
      await repo.endListenTogetherRoom('r3');
      expect(client.eapiCalls.last, '/api/listen/together/end/v2');
      expect(client.payloads.last['roomId'], 'r3');

      client.nextResponse = {
        'code': 200,
        'data': {'success': false},
        'message': '房间已结束',
      };
      await expectLater(
        repo.endListenTogetherRoom('r3'),
        throwsA(
          isA<ApiException>().having((e) => e.message, 'message', '房间已结束'),
        ),
      );
    });

    test('heartbeat, play command, playlist and song details', () async {
      final client = await recordingClient();
      final repo = NeteaseRepository(client);

      client.nextResponse = {
        'code': 200,
        'data': {'result': true, 'timeSpan': 321},
      };
      final span = await repo.sendListenTogetherHeartbeat(
        roomId: 'r1',
        songId: 101,
        playing: true,
        progress: const Duration(milliseconds: 1500),
      );
      expect(client.eapiCalls.last, '/api/listen/together/heartbeat');
      expect(client.payloads.last['roomId'], 'r1');
      expect(client.payloads.last['songId'], '101');
      expect(client.payloads.last['playStatus'], 'PLAY');
      expect(client.payloads.last['progress'], 1500);
      expect(span, 321);

      client.nextResponse = {
        'code': 200,
        'data': {'result': true},
      };
      await repo.reportListenTogetherCommand(
        roomId: 'r1',
        commandType: 'GOTO',
        targetSongId: 102,
        formerSongId: 101,
        progressMs: 2000,
        playing: false,
        clientSeq: 4,
      );
      expect(
        client.eapiCalls.last,
        '/api/listen/together/play/command/report',
      );
      final info =
          jsonDecode(client.payloads.last['commandInfo']! as String)
              as Map<String, dynamic>;
      expect(info['commandType'], 'GOTO');
      expect(info['targetSongId'], '102');
      expect(info['formerSongId'], '101');
      expect(info['progress'], 2000);
      expect(info['playStatus'], 'PAUSE');
      expect(info['clientSeq'], 4);

      client.nextResponse = {
        'code': 200,
        'data': {
          'playlist': {
            'displayList': {
              'result': [101, 102],
            },
          },
        },
      };
      final playback = await repo.fetchListenTogetherPlayback('r1');
      expect(
        client.eapiCalls.last,
        '/api/listen/together/sync/playlist/get',
      );
      expect(playback.playlist!.displaySongIds, [101, 102]);

      client.nextResponse = {
        'code': 200,
        'data': {'result': true},
      };
      await repo.reportListenTogetherPlaylist(
        roomId: 'r1',
        userId: 7,
        version: 2,
        songIds: [101, 102],
        randomSongIds: [102, 101],
      );
      expect(
        client.eapiCalls.last,
        '/api/listen/together/sync/list/command/report',
      );
      final param =
          jsonDecode(client.payloads.last['playlistParam']! as String)
              as Map<String, dynamic>;
      expect(param['commandType'], 'REPLACE');
      expect(param['displayList'], ['101', '102']);
      expect(param['randomList'], ['102', '101']);
      expect((param['version'] as List).single, {
        'userId': '7',
        'version': 2,
      });

      client.nextResponse = {
        'code': 200,
        'songs': [
          {
            'id': 101,
            'name': '第一首',
            'ar': [
              {'id': 1, 'name': '歌手甲'},
            ],
            'al': {'id': 2, 'name': '专辑', 'picUrl': 'c'},
            'dt': 180000,
          },
        ],
      };
      final tracks = await repo.fetchSongDetails([101, 101, 0]);
      expect(client.weapiCalls.last, '/v3/song/detail');
      final c = jsonDecode(client.payloads.last['c']! as String) as List;
      expect(c, [
        {'id': 101},
      ]);
      expect(tracks.single.title, '第一首');
    });
  });

  group('动态发布 repository', () {
    test('publishEvent sends pictures via weapi and falls back to eapi', () async {
      final client = await recordingClient();
      final repo = NeteaseRepository(client);
      const picture = NeteaseEventPicture(
        originId: '11',
        squareId: '22',
        rectangleId: '33',
        format: 'jpg',
        width: 800,
        height: 600,
      );

      client.nextResponse = {
        'code': 200,
        'event': {'id': 555},
      };
      final id = await repo.publishEvent(
        text: '今天天气不错',
        pictures: const [picture],
      );
      expect(id, 555);
      expect(client.weapiCalls.single, '/share/friends/resource');
      final payload = client.payloads.single;
      expect(payload['type'], 'noresource');
      expect(payload['msg'], '今天天气不错');
      expect((payload['uuid']! as String).length, 32);
      final pics = jsonDecode(payload['pics']! as String) as List;
      expect(pics.single['originId'], '11');
      expect(pics.single['squareId'], '22');
      expect(pics.single['rectangleId'], '33');
      expect(pics.single['format'], 'jpg');

      client.responsesByPath['/share/friends/resource'] = {
        'code': 400,
        'message': 'weapi failed',
      };
      client.responsesByPath['/api/share/friends/resource'] = {
        'code': 200,
        'event': {'id': 556},
      };
      final fallbackId = await repo.publishEvent(text: '兜底发布');
      expect(fallbackId, 556);
      expect(client.eapiCalls.last, '/api/share/friends/resource');

      client.responsesByPath.clear();
      client.nextResponse = {
        'code': 200,
        'event': {'id': 557},
      };
      final songEventId = await repo.publishEvent(text: '分享', songId: 101);
      expect(songEventId, 557);
      expect(client.eapiCalls.last, '/api/share/friends/resource');
      expect(client.payloads.last['type'], 'song');
      expect(client.payloads.last['id'], '101');

      await expectLater(
        repo.publishEvent(text: '   '),
        throwsA(isA<ApiException>()),
      );
    });

    test('event image token and registration endpoints', () async {
      final client = await recordingClient();
      final repo = NeteaseRepository(client);

      client.nextResponse = {
        'code': 200,
        'result': {
          'bucket': 'yyimgs',
          'docId': 'doc-9',
          'objectKey': 'k/pic.jpg',
          'token': 'tok',
        },
      };
      final token = await repo.allocEventImageToken(
        filename: 'pic.jpg',
        ext: 'jpg',
        md5: 'abc',
        length: 123,
      );
      expect(client.weapiCalls.single, '/nos/token/alloc');
      expect(client.payloads.single['bucket'], 'yyimgs');
      expect(client.payloads.single['type'], 'other');
      expect(client.payloads.single['nos_product'], '0');
      expect(token.docId, 'doc-9');
      expect(token.objectKey, 'k/pic.jpg');

      client.nextResponse = {
        'code': 200,
        'picSubtype': 'jpg',
        'picInfo': {
          'originId': 11,
          'squareId': 22,
          'rectangleId': 33,
          'pcSquareId': 44,
          'pcRectangleId': 55,
          'originJpgId': 66,
          'format': 'jpg',
          'width': 800,
          'height': 600,
        },
      };
      final picture = await repo.registerEventImage(
        imgId: 'doc-9',
        format: 'jpg',
      );
      expect(client.weapiCalls.last, '/upload/event/img/v1');
      expect(client.payloads.last['imgid'], 'doc-9');
      expect(picture.originId, '11');
      expect(picture.squareId, '22');
      expect(picture.rectangleId, '33');
      expect(picture.pcSquareId, '44');
      expect(picture.pcRectangleId, '55');
      expect(picture.originJpgId, '66');
      expect(picture.format, 'jpg');
      expect(picture.width, 800);
      expect(picture.height, 600);
    });
  });

  group('一起听 controller', () {
    Future<ProviderContainer> containerFor(
      _FakeRepo repo,
      _RecordingPlayer player, {
      int userId = 7,
    }) async {
      final container = ProviderContainer(
        overrides: [
          neteaseClientProvider.overrideWithValue(await recordingClient()),
          neteaseRepositoryProvider.overrideWithValue(repo),
          neteaseAuthProvider.overrideWith(() => _FakeAuth(userId)),
          playerStateProvider.overrideWith(() => player),
          playbackPositionProvider.overrideWithValue(
            const AsyncValue.data(Duration(seconds: 2)),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('loadStatus enters the room and applies remote play commands', () async {
      final repo = _FakeRepo(await recordingClient())
        ..status = const ListenTogetherStatus(
          inRoom: true,
          room: ListenTogetherRoom(
            roomId: 'r1',
            creatorId: '9',
            users: [ListenTogetherUser(userId: '7', nickname: '我')],
          ),
        )
        ..playback = ListenTogetherPlayback.fromJson({
          'data': {
            'playlist': {
              'displayList': {
                'result': [101, 102],
              },
            },
            'playCommand': {
              'userId': '9',
              'commandType': 'GOTO',
              'targetSongId': '102',
              'progress': 1200,
              'playStatus': 'PLAY',
              'serverSeq': 5,
            },
          },
        })
        ..songDetails[101] = _track101
        ..songDetails[102] = _track102;
      final player = _RecordingPlayer();
      final container = await containerFor(repo, player);

      await container.read(listenTogetherProvider.notifier).loadStatus();

      final state = container.read(listenTogetherProvider);
      expect(state.inRoom, isTrue);
      expect(state.room!.roomId, 'r1');
      expect(state.roomPlaylist.map((t) => t.songId), [101, 102]);
      expect(state.lastCommandSeq, 5);
      expect(state.lastCommandType, 'GOTO');
      expect(player.playTracksCalls.single['startIndex'], 1);
      expect(
        (player.playTracksCalls.single['tracks']! as List<MediaTrack>)
            .map((t) => t.songId),
        [101, 102],
      );
      expect(player.seekCalls.single, const Duration(milliseconds: 1200));
      expect(player.playCalls, 1);
      expect(player.pauseCalls, 0);

      // 同一指令不会重复应用；自己的指令只记录序号。
      repo.playback = ListenTogetherPlayback.fromJson({
        'data': {
          'playCommand': {
            'userId': '7',
            'commandType': 'PAUSE',
            'targetSongId': '101',
            'serverSeq': 6,
          },
        },
      });
      await container.read(listenTogetherProvider.notifier).syncPlayback();
      expect(player.pauseCalls, 0);
      expect(container.read(listenTogetherProvider).lastCommandSeq, 6);

      // 过期指令被忽略。
      repo.playback = ListenTogetherPlayback.fromJson({
        'data': {
          'playCommand': {
            'userId': '9',
            'commandType': 'PAUSE',
            'targetSongId': '101',
            'serverSeq': 4,
          },
        },
      });
      await container.read(listenTogetherProvider.notifier).syncPlayback();
      expect(player.pauseCalls, 0);
    });

    test('create, join, leave and report helpers', () async {
      final repo = _FakeRepo(await recordingClient())
        ..songDetails[101] = _track101
        ..songDetails[102] = _track102;
      final player = _RecordingPlayer();
      final container = await containerFor(repo, player);
      final controller = container.read(listenTogetherProvider.notifier);

      expect(await controller.join('无效链接'), isFalse);
      expect(container.read(listenTogetherProvider).error, contains('邀请链接无效'));
      expect(repo.acceptCalls, isEmpty);

      expect(await controller.createRoom(), isTrue);
      expect(repo.createCalls, 1);
      expect(container.read(listenTogetherProvider).room!.roomId, 'room-1');

      await controller.leave();
      expect(repo.endCalls, ['room-1']);
      expect(container.read(listenTogetherProvider).inRoom, isFalse);

      expect(
        await controller.join(
          'https://st.music.163.com/listen-together/share/?roomId=r3&inviterId=9',
        ),
        isTrue,
      );
      expect(repo.acceptCalls.single, {'roomId': 'r3', 'inviterId': '9'});
      expect(container.read(listenTogetherProvider).room!.roomId, 'room-join');

      expect(await controller.reportCurrentState(), isTrue);
      expect(await controller.reportCurrentState(commandType: 'PROGRESS'), isTrue);
      expect(repo.commandCalls, hasLength(2));
      expect(repo.commandCalls.first, {
        'roomId': 'room-join',
        'commandType': 'PLAY',
        'targetSongId': 101,
        'formerSongId': -1,
        'progressMs': 2000,
        'playing': true,
        'clientSeq': 1,
      });
      expect(repo.commandCalls.last['clientSeq'], 2);

      expect(await controller.reportCurrentQueue(), isTrue);
      expect(repo.playlistCalls.single['roomId'], 'room-join');
      expect(repo.playlistCalls.single['userId'], 7);
      expect(repo.playlistCalls.single['version'], 1);
      expect(repo.playlistCalls.single['songIds'], [101, 102]);
      expect(
        container.read(listenTogetherProvider).roomPlaylist.map((t) => t.songId),
        [101, 102],
      );

      await controller.sendHeartbeat();
      expect(repo.heartbeatCalls.single, {
        'roomId': 'room-join',
        'songId': 101,
        'playing': true,
        'progress': 2000,
      });
    });
  });

  group('一起听 page', () {
    testWidgets('logged-out prompt', (tester) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      await tester.pumpWidget(
        _wrap(const ListenTogetherPage(), prefs: prefs, client: client, repo: repo),
      );
      await tester.pumpAndSettle();
      expect(find.text('登录网易云账号后使用一起听'), findsOneWidget);
      expect(find.text('去登录'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('create, sync and leave a room', (tester) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)
        ..createPayload = const ListenTogetherRoomPayload(
          room: ListenTogetherRoom(
            roomId: 'room-2',
            creatorId: '7',
            users: [
              ListenTogetherUser(userId: '7', nickname: '我'),
              ListenTogetherUser(userId: '8', nickname: '好友'),
            ],
          ),
        );
      await tester.pumpWidget(
        _wrap(
          const ListenTogetherPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('创建一起听房间'), findsOneWidget);

      await tester.tap(find.text('创建一起听房间'));
      await tester.pumpAndSettle();
      expect(repo.createCalls, 1);
      expect(find.text('房间号 room-2'), findsOneWidget);
      expect(find.text('我'), findsOneWidget);
      expect(find.text('好友'), findsOneWidget);
      expect(find.text('房主'), findsOneWidget);

      await tester.tap(find.text('同步当前队列'));
      await tester.pumpAndSettle();
      expect(repo.playlistCalls.single['roomId'], 'room-2');
      expect(find.text('已同步当前队列到房间'), findsOneWidget);

      await tester.tap(find.text('分享邀请'));
      await tester.pumpAndSettle();
      expect(find.text('已复制邀请链接，发给好友即可加入'), findsOneWidget);

      await tester.tap(find.text('结束一起听'));
      await tester.pumpAndSettle();
      expect(find.text('确定要结束 / 退出当前一起听房间吗？'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '结束'));
      await tester.pumpAndSettle();
      expect(repo.endCalls, ['room-2']);
      expect(find.text('创建一起听房间'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('join with an invitation link', (tester) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      await tester.pumpWidget(
        _wrap(
          const ListenTogetherPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'https://st.music.163.com/listen-together/share/?roomId=r9&inviterId=12',
      );
      await tester.tap(find.widgetWithText(FilledButton, '加入'));
      await tester.pumpAndSettle();
      expect(repo.acceptCalls.single, {'roomId': 'r9', 'inviterId': '12'});
      expect(find.text('房间号 room-join'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('动态发表图片', () {
    test('EventImageUploadService uploads through alloc/NOS/register', () async {
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      final transport = _FakeTransport();
      final service = EventImageUploadService(repo, transport: transport);
      final bytes = Uint8List.fromList([1, 2, 3, 4]);
      final md5 = crypto.md5.convert(bytes);

      final picture = await service.uploadImage(
        filename: 'photo.jpg',
        bytes: bytes,
      );

      expect(picture.originId, '11');
      expect(repo.allocCalls.single, {
        'filename': 'photo.jpg',
        'ext': 'jpg',
        'md5': md5.toString(),
        'length': 4,
      });
      final upload = transport.uploads.single;
      expect(
        upload['url'],
        'https://nosup-hz1.127.net/yyimgs/dir/pic.jpg'
        '?offset=0&complete=true&version=1.0',
      );
      final headers = upload['headers'] as Map<String, String>;
      expect(headers['x-nos-token'], 'nos-token');
      expect(headers['Content-Type'], 'image/jpeg');
      expect(headers['Content-MD5'], base64Encode(md5.bytes));
      expect(repo.registerCalls.single, {'imgId': 'doc-1', 'format': 'jpg'});
    });

    test('EventImageUploadService surfaces API failures', () async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)..failRegister = true;
      final service = EventImageUploadService(
        repo,
        transport: _FakeTransport(),
      );
      await expectLater(
        service.uploadImage(
          filename: 'fail.png',
          bytes: Uint8List.fromList([1]),
        ),
        throwsA(
          isA<CloudUploadException>().having(
            (error) => error.message,
            'message',
            '图片登记失败',
          ),
        ),
      );
    });

    testWidgets('composer publishes text with uploaded images', (tester) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      final transport = _FakeTransport();
      final service = EventImageUploadService(repo, transport: transport);
      final picked = PickedEventImage(
        name: 'photo.png',
        readBytes: () async => Uint8List.fromList([1, 2, 3]),
      );
      await tester.pumpWidget(
        _wrap(
          const _ComposerHost(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
          extra: [
            eventImageUploadServiceProvider.overrideWithValue(service),
            eventImagePickerProvider.overrideWithValue(
              ({int limit = 9}) async => [picked],
            ),
          ],
        ),
      );
      await tester.tap(find.text('打开发布动态'));
      await tester.pumpAndSettle();
      expect(find.text('发布动态'), findsOneWidget);

      // 空内容发布会提示错误。
      await tester.tap(find.widgetWithText(FilledButton, '发布'));
      await tester.pumpAndSettle();
      expect(find.text('写点什么或选择图片再发布吧'), findsOneWidget);
      expect(repo.publishCalls, isEmpty);

      await tester.enterText(find.byType(TextField), '今天天气不错');
      await tester.tap(find.text('添加图片（0/9）'));
      await tester.pumpAndSettle();
      expect(find.text('添加图片（1/9）'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, '发布'));
      await tester.pumpAndSettle();

      expect(transport.uploads, hasLength(1));
      expect(repo.registerCalls.single['format'], 'png');
      expect(repo.publishCalls.single['text'], '今天天气不错');
      final pictures =
          repo.publishCalls.single['pictures']! as List<NeteaseEventPicture>;
      expect(pictures.single.originId, '11');
      expect(find.text('结果：true'), findsOneWidget);
    });

    testWidgets('composer reports upload errors without leaving', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client)..failRegister = true;
      final service = EventImageUploadService(
        repo,
        transport: _FakeTransport(),
      );
      final picked = PickedEventImage(
        name: 'photo.jpg',
        readBytes: () async => Uint8List.fromList([1, 2]),
      );
      await tester.pumpWidget(
        _wrap(
          const _ComposerHost(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
          extra: [
            eventImageUploadServiceProvider.overrideWithValue(service),
            eventImagePickerProvider.overrideWithValue(
              ({int limit = 9}) async => [picked],
            ),
          ],
        ),
      );
      await tester.tap(find.text('打开发布动态'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加图片（0/9）'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '发布'));
      await tester.pumpAndSettle();

      expect(find.text('图片登记失败'), findsOneWidget);
      expect(repo.publishCalls, isEmpty);
      expect(find.text('发布动态'), findsOneWidget);
    });

    testWidgets('moments page offers the publish action', (tester) async {
      final client = await recordingClient();
      final repo = _FakeRepo(client);
      await tester.pumpWidget(
        _wrap(
          const MomentsPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('发布动态'), findsOneWidget);

      await tester.tap(find.byTooltip('发布动态'));
      await tester.pumpAndSettle();
      expect(find.text('发布动态'), findsWidgets);
      expect(find.text('添加图片（0/9）'), findsOneWidget);
    });
  });
}
