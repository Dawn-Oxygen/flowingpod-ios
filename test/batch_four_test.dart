import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/api/netease_cookie_store.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/playlist_ref.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/netease_event.dart';
import 'package:flowingpod/core/models/netease_mv.dart';
import 'package:flowingpod/core/models/netease_quality.dart';
import 'package:flowingpod/core/models/netease_user.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/core/models/song_lyric.dart';
import 'package:flowingpod/data/repositories/local_playlist_repository.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/data/services/background_download.dart';
import 'package:flowingpod/data/services/download_service.dart';
import 'package:flowingpod/features/discovery/artist_page.dart';
import 'package:flowingpod/features/discovery/mv_player_page.dart';
import 'package:flowingpod/features/library/downloads_tab.dart';
import 'package:flowingpod/features/library/playlist_detail_page.dart';
import 'package:flowingpod/features/moments/moments_page.dart';
import 'package:flowingpod/features/player/lyric_view.dart';
import 'package:flowingpod/features/profile/cloud_music_page.dart';
import 'package:flowingpod/features/search/netease_typed_results.dart';
import 'package:flowingpod/state/lyric_provider.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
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

class _FakeFourRepo extends NeteaseRepository {
  _FakeFourRepo(super.client);

  List<NeteaseEvent> followEvents = const [];
  List<NeteaseEvent> userEvents = const [];
  List<NeteaseMv> searchMvsResult = const [];
  List<NeteaseMv> artistMvs = const [];
  NeteaseMv? mvDetail;
  String? mvUrl = 'https://cdn.example.com/mv.mp4';
  List<MediaTrack> cloudTracks = const [];
  NeteaseArtistDetail? artistDetail;

  final List<Map<String, Object?>> likeCalls = [];
  final List<int> deleteEventIds = [];
  final List<Map<String, Object?>> forwardCalls = [];
  final List<Map<String, Object?>> sharedTracks = [];
  final List<List<int>> deletedCloudIds = [];
  final List<String> searchedMvKeywords = [];

  @override
  Future<List<NeteaseEvent>> fetchFollowEvents({
    int lastTime = -1,
    int pageSize = 20,
  }) async => followEvents;

  @override
  Future<List<NeteaseEvent>> fetchUserEvents(
    int userId, {
    int lastTime = -1,
    int limit = 30,
  }) async => userEvents;

  @override
  Future<void> likeResource({
    required String threadId,
    required bool like,
    int? cid,
  }) async {
    likeCalls.add({'threadId': threadId, 'like': like, 'cid': cid});
  }

  @override
  Future<void> deleteEvent(int eventId) async {
    deleteEventIds.add(eventId);
  }

  @override
  Future<void> forwardEvent({
    required int eventId,
    required int eventUserId,
    String content = '',
  }) async {
    forwardCalls.add({
      'eventId': eventId,
      'eventUserId': eventUserId,
      'content': content,
    });
  }

  @override
  Future<void> shareTrackToEvent(
    MediaTrack track, {
    String message = '',
  }) async {
    sharedTracks.add({'songId': track.songId, 'message': message});
  }

  @override
  Future<String?> fetchMvUrl(int mvId, {int r = 1080}) async => mvUrl;

  @override
  Future<NeteaseMv> fetchMvDetail(int mvId) async =>
      mvDetail ?? NeteaseMv(id: mvId, name: 'MV$mvId');

  @override
  Future<List<NeteaseMv>> fetchArtistMvs(
    int artistId, {
    int limit = 30,
    int offset = 0,
  }) async => artistMvs;

  @override
  Future<List<NeteaseMv>> searchMvs(
    String keyword, {
    int page = 1,
    bool includeAccount = true,
  }) async {
    searchedMvKeywords.add(keyword);
    return searchMvsResult;
  }

  @override
  Future<List<MediaTrack>> fetchUserCloud({
    int limit = 30,
    int offset = 0,
  }) async => offset == 0 ? cloudTracks : const [];

  @override
  Future<void> deleteCloudSongs(List<int> songIds) async {
    deletedCloudIds.add(songIds);
  }

  @override
  Future<NeteaseArtistDetail> fetchArtistDetail(int artistId) async =>
      artistDetail ??
      const NeteaseArtistDetail(
        artist: NeteaseArtistCard(id: 0, name: '测试歌手'),
        hotSongs: [],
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
  }) async => const [];
}

/// 补充下载地址解析（用于 BackgroundDownloadClient 测试）。
class _DownloadRepo extends _FakeFourRepo {
  _DownloadRepo(super.client);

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

class _FakeBackgroundClient implements BackgroundDownloadClient {
  bool fail = false;
  String? baseDir;
  final List<Map<String, String>> requests = [];

  @override
  Future<void> start() async {}

  @override
  Future<String> download({
    required String taskId,
    required String url,
    required String filename,
    required String directory,
    required Map<String, String> headers,
    required String metaData,
    void Function(double progress)? onProgress,
  }) async {
    requests.add({
      'taskId': taskId,
      'url': url,
      'filename': filename,
      'directory': directory,
    });
    onProgress?.call(0.5);
    onProgress?.call(1.0);
    if (fail) {
      throw const BackgroundDownloadException('下载失败：网络中断或服务器无响应');
    }
    final target =
        baseDir ?? Directory.systemTemp.createTempSync('flowingpod_bg_dl').path;
    final file = File('$target${Platform.pathSeparator}$filename');
    await file.writeAsBytes(const [1, 2, 3]);
    return file.path;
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
  static final List<List<MediaTrack>> played = [];
  static final List<MediaTrack> playedSingles = [];

  @override
  PlayerState build() => const PlayerState();

  @override
  Future<void> playTracks(
    List<MediaTrack> tracks, {
    int startIndex = 0,
  }) async {
    played.add(tracks);
  }

  @override
  Future<void> playTrack(MediaTrack track) async {
    playedSingles.add(track);
  }
}

class _FakeDownloadService extends DownloadService {
  _FakeDownloadService(super.repository);

  final List<int> queuedIds = [];

  @override
  Future<QueuedDownload> enqueue(
    MediaTrack track, {
    NeteaseQuality? quality,
    String? directory,
  }) async {
    queuedIds.add(track.songId);
    return QueuedDownload(
      file: File('${directory ?? Directory.systemTemp.path}/fake.mp3'),
      qualityLabel: '极高',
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
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    _IdlePlayer.played.clear();
    _IdlePlayer.playedSingles.clear();
  });

  Future<_RecordingClient> recordingClient() async =>
      _RecordingClient(await NeteaseCookieStore.load(prefs));

  group('Moments MV and cloud endpoints', () {
    test('event feed calls eapi and parses shared song', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'event': [
          {
            'id': 9001,
            'type': 18,
            'user': {
              'userId': 8,
              'nickname': '动态用户',
              'avatarUrl': 'https://img/a.png',
            },
            'json': jsonEncode({
              'song': {
                'id': 55,
                'name': '分享曲',
                'artists': [
                  {'id': 9, 'name': '歌手A'},
                ],
                'album': {'id': 3, 'name': '专辑', 'picUrl': 'https://img/c'},
                'duration': 200000,
              },
              'msg': '好听',
            }),
            'pics': [
              {'originUrl': 'https://img/p1'},
            ],
            'info': {
              'commentThreadId': 'A_EV_2_9001',
              'likedCount': 2,
              'commentCount': 1,
              'shareCount': 3,
            },
            'showTime': 1700000000000,
          },
        ],
      };
      final repo = NeteaseRepository(client);
      final events = await repo.fetchFollowEvents(
        lastTime: 123,
        pageSize: 10,
      );

      expect(client.eapiCalls.single, '/api/v1/event/get');
      expect(client.payloads.single['pagesize'], 10);
      expect(client.payloads.single['lasttime'], 123);
      expect(events, hasLength(1));
      final event = events.single;
      expect(event.id, 9001);
      expect(event.type, 18);
      expect(event.userId, 8);
      expect(event.nickname, '动态用户');
      expect(event.text, '好听');
      expect(event.threadId, 'A_EV_2_9001');
      expect(event.likedCount, 2);
      expect(event.commentCount, 1);
      expect(event.shareCount, 3);
      expect(event.time, 1700000000000);
      expect(event.song?.songId, 55);
      expect(event.song?.title, '分享曲');
      expect(event.song?.artist, '歌手A');
      expect(event.song?.artistId, 9);
      expect(event.song?.albumId, 3);
      expect(event.pictures, ['https://img/p1']);
    });

    test('user events read events array and fallback thread id', () async {
      final client = await recordingClient();
      client.nextResponse = {
        'code': 200,
        'events': [
          {
            'id': 12,
            'events': 12,
            'type': 17,
            'user': {'userId': 3, 'nickname': '我'},
            'json': jsonEncode({'msg': '今天心情不错'}),
            'info': {'commentThreadId': '', 'likedCount': 0},
            'showTime': 1700000000000,
          },
        ],
      };
      final repo = NeteaseRepository(client);
      final events = await repo.fetchUserEvents(
        8,
        lastTime: 99,
        limit: 15,
      );
      expect(client.eapiCalls.single, '/api/event/get/8');
      expect(client.payloads.single['getcounts'], true);
      expect(client.payloads.single['time'], 99);
      expect(client.payloads.single['limit'], 15);
      expect(client.payloads.single['total'], false);
      expect(events.single.text, '今天心情不错');
      expect(events.single.effectiveThreadId, 'A_EV_2_12');
    });

    test('forward event parses nested event', () {
      final event = NeteaseEvent.fromJson({
        'id': 20,
        'type': 22,
        'user': {'userId': 4, 'nickname': '转发者'},
        'json': jsonEncode({
          'msg': '转发一下',
          'event': {
            'id': 19,
            'type': 17,
            'user': {'userId': 5, 'nickname': '原作者'},
            'json': jsonEncode({'msg': '原文'}),
            'showTime': 1700000000000,
          },
        }),
      });
      expect(event.text, '转发一下');
      expect(event.forward?.nickname, '原作者');
      expect(event.forward?.text, '原文');
    });

    test('like/unlike, delete, forward and share endpoints', () async {
      final client = await recordingClient();
      final repo = NeteaseRepository(client);

      await repo.likeResource(
        threadId: 'A_EV_2_9001',
        like: true,
        cid: 9001,
      );
      expect(client.eapiCalls.last, '/api/resource/like');
      expect(client.payloads.last['threadId'], 'A_EV_2_9001');
      expect(client.payloads.last['cid'], 9001);

      await repo.likeResource(threadId: 'A_EV_2_9001', like: false);
      expect(client.eapiCalls.last, '/api/resource/unlike');

      await repo.deleteEvent(77);
      expect(client.eapiCalls.last, '/api/event/delete');
      expect(client.payloads.last['id'], '77');

      await repo.forwardEvent(
        eventId: 88,
        eventUserId: 9,
        content: ' 转发语 ',
      );
      expect(client.eapiCalls.last, '/api/event/forward');
      expect(client.payloads.last['id'], '88');
      expect(client.payloads.last['eventUserId'], '9');
      expect(client.payloads.last['forwards'], '转发语');

      await repo.shareTrackToEvent(
        const MediaTrack(songId: 55, title: '分享曲', artist: '歌手', cover: ''),
        message: ' 推荐 ',
      );
      expect(client.eapiCalls.last, '/api/share/friends/resource');
      expect(client.payloads.last['type'], 'song');
      expect(client.payloads.last['id'], '55');
      expect(client.payloads.last['msg'], '推荐');
    });

    test('MV search, artist MVs, detail and URL use expected APIs', () async {
      final client = await recordingClient();
      final repo = NeteaseRepository(client);

      client.nextResponse = {
        'code': 200,
        'result': {
          'mvs': [
            {
              'id': 66,
              'name': '测试MV',
              'artists': [
                {'id': 7, 'name': 'MV歌手'},
              ],
              'cover': 'https://img/mv.jpg',
              'duration': 120000,
              'playCount': 23456,
            },
          ],
        },
      };
      final mvs = await repo.searchMvs('测试');
      expect(client.weapiCalls.single, '/cloudsearch/pc');
      expect(client.payloads.single['type'], 1004);
      expect(client.payloads.single['s'], '测试');
      expect(mvs.single.id, 66);
      expect(mvs.single.name, '测试MV');
      expect(mvs.single.artistName, 'MV歌手');
      expect(mvs.single.artistId, 7);
      expect(mvs.single.duration, const Duration(minutes: 2));
      expect(mvs.single.playCount, 23456);

      client.nextResponse = {
        'code': 200,
        'mvs': [
          {'id': 67, 'name': '歌手MV', 'artistName': '某人', 'duration': 90000},
        ],
      };
      final artistMvs = await repo.fetchArtistMvs(5, limit: 10, offset: 20);
      expect(client.eapiCalls.last, '/api/artist/mvs');
      expect(client.payloads.last['artistId'], 5);
      expect(client.payloads.last['limit'], 10);
      expect(client.payloads.last['offset'], 20);
      expect(client.payloads.last['total'], true);
      expect(artistMvs.single.name, '歌手MV');

      client.nextResponse = {
        'code': 200,
        'data': {
          'id': 66,
          'name': '详情MV',
          'artistName': '详情歌手',
          'duration': 180000,
          'playCount': 5000,
        },
      };
      final detail = await repo.fetchMvDetail(66);
      expect(client.eapiCalls.last, '/api/v1/mv/detail');
      expect(client.payloads.last['id'], 66);
      expect(detail.name, '详情MV');
      expect(detail.artistName, '详情歌手');

      client.nextResponse = {
        'code': 200,
        'data': {'url': 'https://v.example/mv.mp4'},
      };
      final url = await repo.fetchMvUrl(66);
      expect(client.eapiCalls.last, '/api/song/enhance/play/mv/url');
      expect(client.payloads.last['id'], 66);
      expect(client.payloads.last['r'], 1080);
      expect(url, 'https://v.example/mv.mp4');

      client.nextResponse = {
        'code': 200,
        'data': {'url': ''},
      };
      expect(await repo.fetchMvUrl(66), isNull);
    });

    test('cloud deletion sends songIds list', () async {
      final client = await recordingClient();
      final repo = NeteaseRepository(client);
      await repo.deleteCloudSongs([11, 12]);
      expect(client.eapiCalls.single, '/api/cloud/del');
      expect(client.payloads.single['songIds'], ['11', '12']);
    });
  });

  group('Batch operations', () {
    test('downloadTracksInBatch limits concurrency and counts failures', () async {
      final gates = [
        for (var i = 0; i < 4; i++) Completer<void>(),
      ];
      final active = <int>[];
      var maxActive = 0;
      final tracks = [
        for (var i = 1; i <= 4; i++)
          MediaTrack(songId: i, title: '歌$i', artist: '手', cover: ''),
      ];
      final future = downloadTracksInBatch(
        tracks,
        concurrency: 2,
        enqueue: (track) async {
          active.add(track.songId);
          if (active.length > maxActive) maxActive = active.length;
          await gates[track.songId - 1].future;
          active.remove(track.songId);
          if (track.songId == 3) throw const DownloadException('失败');
        },
      );
      await pumpEventQueue();
      expect(active, [1, 2]);
      gates[0].complete();
      gates[1].complete();
      await pumpEventQueue();
      expect(active, [3, 4]);
      gates[2].complete();
      gates[3].complete();
      final result = await future;
      expect(result.succeeded, 3);
      expect(result.failed, 1);
      expect(maxActive, 2);
    });

    test('importAudioFiles copies, sanitizes, deduplicates and skips', () async {
      final source = await Directory.systemTemp.createTemp('flowingpod_import');
      addTearDown(() => source.delete(recursive: true));
      final sourceFile = File('${source.path}${Platform.pathSeparator}src.mp3');
      await sourceFile.writeAsBytes([1, 2, 3]);
      final target = Directory('${source.path}${Platform.pathSeparator}Music');

      final first = await importAudioFiles(target.path, [
        PickedAudioFile(
          name: '歌手 - 歌名.mp3',
          path: sourceFile.path,
          readBytes: () async => Uint8List(0),
        ),
        PickedAudioFile(
          name: '本地.flac',
          readBytes: () async => Uint8List.fromList([9, 8, 7]),
        ),
        PickedAudioFile(
          name: 'a/b:c.wav',
          readBytes: () async => Uint8List.fromList([4]),
        ),
        PickedAudioFile(
          name: '封面.jpg',
          readBytes: () async => Uint8List.fromList([0]),
        ),
      ]);
      expect(first.imported, 3);
      expect(first.skipped, 1);
      expect(
        await File(
          '${target.path}${Platform.pathSeparator}歌手 - 歌名.mp3',
        ).readAsBytes(),
        [1, 2, 3],
      );
      expect(
        await File(
          '${target.path}${Platform.pathSeparator}本地.flac',
        ).readAsBytes(),
        [9, 8, 7],
      );
      expect(
        await File('${target.path}${Platform.pathSeparator}a_b_c.wav').exists(),
        isTrue,
      );

      final second = await importAudioFiles(target.path, [
        PickedAudioFile(
          name: '本地.flac',
          readBytes: () async => Uint8List.fromList([5]),
        ),
      ]);
      expect(second.imported, 1);
      expect(
        await File(
          '${target.path}${Platform.pathSeparator}本地 (1).flac',
        ).readAsBytes(),
        [5],
      );
    });
  });

  group('Background download client', () {
    test('downloads through injected client and streams progress', () async {
      final client = await recordingClient();
      final tempDir = await Directory.systemTemp.createTemp('flowingpod_bg');
      addTearDown(() => tempDir.delete(recursive: true));
      final background = _FakeBackgroundClient()..baseDir = tempDir.path;
      final service = DownloadService(
        _DownloadRepo(client),
        backgroundDownloader: background,
      );
      final events = <DownloadProgress>[];
      final sub = service.progressStream.listen(events.add);
      const track = MediaTrack(
        songId: 301,
        title: '后台歌',
        artist: '歌手',
        cover: '',
      );
      final result = await service.enqueue(track, directory: tempDir.path);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(background.requests, hasLength(1));
      expect(background.requests.single['url'], 'https://cdn.example.com/audio/song.mp3');
      expect(background.requests.single['filename'], '歌手 - 后台歌.mp3');
      expect(background.requests.single['directory'], 'Music');
      expect(background.requests.single['taskId'], contains('301'));
      expect(result.qualityLabel, '极高');
      expect(result.file.path, endsWith('歌手 - 后台歌.mp3'));
      expect(await result.file.length(), 3);
      expect(events.any((event) => event.done), isTrue);
      expect(service.activeDownloads, isEmpty);
      service.dispose();
    });

    test('reports failure through DownloadException and stream', () async {
      final client = await recordingClient();
      final tempDir = await Directory.systemTemp.createTemp('flowingpod_bg2');
      addTearDown(() => tempDir.delete(recursive: true));
      final background = _FakeBackgroundClient()..fail = true;
      final service = DownloadService(
        _DownloadRepo(client),
        backgroundDownloader: background,
      );
      final events = <DownloadProgress>[];
      final sub = service.progressStream.listen(events.add);
      const track = MediaTrack(
        songId: 302,
        title: '失败歌',
        artist: '歌手',
        cover: '',
      );
      await expectLater(
        service.enqueue(track, directory: tempDir.path),
        throwsA(isA<DownloadException>()),
      );
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(events.any((event) => event.error != null), isTrue);
      expect(service.activeDownloads, isEmpty);
      service.dispose();
    });
  });

  group('Lyric font scale', () {
    test('provider clamps and persists scale', () async {
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      expect(container.read(lyricFontScaleProvider), 1.0);
      await container.read(lyricFontScaleProvider.notifier).setScale(2.0);
      expect(container.read(lyricFontScaleProvider), 1.4);
      expect(prefs.getDouble(LyricFontScaleController.prefsKey), 1.4);
      await container.read(lyricFontScaleProvider.notifier).setScale(0.1);
      expect(container.read(lyricFontScaleProvider), 0.8);
      await container.read(lyricFontScaleProvider.notifier).reset();
      expect(container.read(lyricFontScaleProvider), 1.0);
    });

    testWidgets('LyricView scales lyrics by saved font scale', (tester) async {
      await prefs.setDouble(LyricFontScaleController.prefsKey, 1.4);
      const track = MediaTrack(title: '歌', artist: '手', cover: '', songId: 42);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseLyricProvider(42).overrideWith(
              (ref) async => SongLyric.parse(
                lrc: '[00:00.00]第一行\n[00:05.00]第二行',
                translation: '',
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
      final line = tester.widget<Text>(find.text('第一行'));
      expect(line.style?.fontSize, closeTo(24 * 1.4, 0.01));
      expect(find.text('字号 140%'), findsOneWidget);
    });
  });

  group('Moments page', () {
    const song = MediaTrack(
      songId: 501,
      title: '动态里的歌',
      artist: '分享歌手',
      cover: '',
    );
    final ownEvent = NeteaseEvent(
      id: 101,
      type: 18,
      userId: 7,
      nickname: '我自己',
      text: '我的动态文案',
      time: 1700000000000,
      threadId: 'A_EV_2_101',
      likedCount: 3,
      commentCount: 2,
      song: song,
    );
    final otherEvent = NeteaseEvent(
      id: 102,
      type: 17,
      userId: 8,
      nickname: '好友甲',
      text: '好友的文字动态',
      time: 1700000000000,
      threadId: 'A_EV_2_102',
      likedCount: 0,
    );

    testWidgets('logged-out view prompts login', (tester) async {
      final client = await recordingClient();
      final repo = _FakeFourRepo(client);
      await tester.pumpWidget(
        _wrapPage(
          const MomentsPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(null),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('登录网易云账号后查看好友动态'), findsOneWidget);
      expect(find.text('去登录'), findsOneWidget);
    });

    testWidgets('renders feed and toggles like', (tester) async {
      final client = await recordingClient();
      final repo = _FakeFourRepo(client)..followEvents = [ownEvent, otherEvent];
      await tester.pumpWidget(
        _wrapPage(
          const MomentsPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('我的动态文案'), findsOneWidget);
      expect(find.text('好友的文字动态'), findsOneWidget);
      expect(find.text('动态里的歌'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);

      await tester.tap(find.text('3'));
      await tester.pump();
      expect(find.text('4'), findsOneWidget);
      expect(repo.likeCalls, hasLength(1));
      expect(repo.likeCalls.single['threadId'], 'A_EV_2_101');
      expect(repo.likeCalls.single['like'], true);
      expect(repo.likeCalls.single['cid'], 101);

      await tester.tap(find.text('动态里的歌'));
      await tester.pumpAndSettle();
      expect(_IdlePlayer.playedSingles.single.songId, 501);
    });

    testWidgets('forwards, deletes own event and shows snackbars', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeFourRepo(client)..followEvents = [ownEvent];
      await tester.pumpWidget(
        _wrapPage(
          const MomentsPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('转发'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '转发语');
      await tester.tap(find.widgetWithText(FilledButton, '转发'));
      await tester.pumpAndSettle();
      expect(repo.forwardCalls, hasLength(1));
      expect(repo.forwardCalls.single['eventId'], 101);
      expect(repo.forwardCalls.single['eventUserId'], 7);
      expect(repo.forwardCalls.single['content'], '转发语');
      expect(find.text('已转发'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));

      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '删除'));
      await tester.pumpAndSettle();
      expect(repo.deleteEventIds, [101]);
      expect(find.text('我的动态文案'), findsNothing);
      expect(find.text('已删除动态'), findsOneWidget);
    });

    testWidgets('shares track to moments from track action menu', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeFourRepo(client);
      // 动作面板条目较多，默认 800x600 画布会把「分享到动态」挤到屏幕外。
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _wrapPage(
          const _TrackMenuHost(track: song),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.tap(find.text('打开菜单'));
      await tester.pumpAndSettle();
      expect(find.text('分享到动态'), findsOneWidget);
      await tester.tap(find.text('分享到动态'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '推荐这首歌');
      await tester.tap(find.widgetWithText(FilledButton, '分享'));
      await tester.pumpAndSettle();
      expect(repo.sharedTracks, hasLength(1));
      expect(repo.sharedTracks.single['songId'], 501);
      expect(repo.sharedTracks.single['message'], '推荐这首歌');
      expect(find.text('已分享到动态'), findsOneWidget);
    });
  });

  group('MV page and search', () {
    testWidgets('MvPlayerPage resolves URL and renders injected surface', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeFourRepo(client)
        ..mvUrl = 'https://cdn.example.com/mv.mp4'
        ..mvDetail = const NeteaseMv(
          id: 66,
          name: '详情MV',
          artistName: 'MV歌手',
          duration: Duration(minutes: 2),
          playCount: 5000,
        );
      await tester.pumpWidget(
        _wrapPage(
          MvPlayerPage(
            mvId: 66,
            title: '初始标题',
            videoBuilder: (context, url) => Text('视频:$url'),
          ),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('详情MV'), findsOneWidget);
      expect(find.text('视频:https://cdn.example.com/mv.mp4'), findsOneWidget);
      expect(find.textContaining('MV歌手'), findsOneWidget);
      expect(find.byTooltip('MV 评论'), findsOneWidget);
    });

    testWidgets('MvPlayerPage reports missing URL and retries', (tester) async {
      final client = await recordingClient();
      final repo = _FakeFourRepo(client)
        ..mvUrl = null
        ..mvDetail = const NeteaseMv(id: 67, name: '无地址MV');
      await tester.pumpWidget(
        _wrapPage(
          MvPlayerPage(
            mvId: 67,
            title: '无地址MV',
            videoBuilder: (context, url) => Text('视频:$url'),
          ),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('该 MV 暂无可用播放地址'), findsOneWidget);
      repo.mvUrl = 'https://cdn.example.com/retry.mp4';
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('视频:https://cdn.example.com/retry.mp4'), findsOneWidget);
    });

    testWidgets('video category lists searched MVs', (tester) async {
      final client = await recordingClient();
      final repo = _FakeFourRepo(client)
        ..searchMvsResult = const [
          NeteaseMv(
            id: 77,
            name: '搜索结果MV',
            artistName: 'MV歌手',
            duration: Duration(minutes: 2),
            playCount: 10000,
          ),
        ];
      await tester.pumpWidget(
        _wrapPage(
          const Scaffold(
            body: NeteaseTypedResults(
              category: NeteaseSearchCategory.video,
              keyword: '测试',
            ),
          ),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(repo.searchedMvKeywords, ['测试']);
      expect(find.text('搜索结果MV'), findsOneWidget);
      expect(find.textContaining('MV歌手'), findsOneWidget);
    });

    testWidgets('ArtistPage exposes MV tab with artist MVs', (tester) async {
      final client = await recordingClient();
      final repo = _FakeFourRepo(client)
        ..artistDetail = const NeteaseArtistDetail(
          artist: NeteaseArtistCard(id: 0, name: '测试歌手'),
          hotSongs: [],
        )
        ..artistMvs = const [
          NeteaseMv(
            id: 88,
            name: '代表MV',
            artistName: '测试歌手',
            duration: Duration(minutes: 3),
          ),
        ];
      await tester.pumpWidget(
        _wrapPage(
          const ArtistPage(artistId: 5, artistName: '测试歌手'),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('MV'), findsOneWidget);
      await tester.tap(find.text('MV'));
      await tester.pumpAndSettle();
      expect(find.text('代表MV'), findsOneWidget);
    });
  });

  group('Cloud delete and batch download UI', () {
    testWidgets('cloud page confirms and deletes a cloud track', (
      tester,
    ) async {
      final client = await recordingClient();
      final repo = _FakeFourRepo(client)
        ..cloudTracks = const [
          MediaTrack(songId: 91, title: '云盘歌', artist: '云盘歌手', cover: ''),
        ];
      await tester.pumpWidget(
        _wrapPage(
          const CloudMusicPage(),
          prefs: prefs,
          client: client,
          repo: repo,
          auth: () => _FakeAuth(7),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('云盘歌'), findsOneWidget);
      await tester.tap(find.byTooltip('从云盘删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '删除'));
      await tester.pumpAndSettle();
      expect(repo.deletedCloudIds, [
        [91],
      ]);
      expect(find.text('云盘歌'), findsNothing);
      expect(find.text('已从云盘删除'), findsOneWidget);
    });

    testWidgets('playlist batch selection downloads all selected tracks', (
      tester,
    ) async {
      final client = await recordingClient();
      final localRepo = LocalPlaylistRepository(prefs);
      final createdList = await localRepo.create('批量下载测试');
      final created = createdList.last;
      await localRepo.addTracks(created.id, const [
        MediaTrack(songId: 601, title: '第一首', artist: '甲', cover: ''),
        MediaTrack(songId: 602, title: '第二首', artist: '乙', cover: ''),
      ]);
      final repo = _FakeFourRepo(client);
      final downloader = _FakeDownloadService(repo);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            neteaseClientProvider.overrideWithValue(client),
            neteaseRepositoryProvider.overrideWithValue(repo),
            neteaseAuthProvider.overrideWith(() => _FakeAuth(7)),
            playerStateProvider.overrideWith(_IdlePlayer.new),
            playbackPositionProvider.overrideWithValue(
              const AsyncValue.data(Duration.zero),
            ),
            downloadServiceProvider.overrideWithValue(downloader),
          ],
          child: MaterialApp(
            home: PlaylistDetailPage(
              playlist: PlaylistRef(
                source: PlaylistSource.local,
                id: created.id,
                title: '批量下载测试',
                count: 2,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('批量操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('全选'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('下载所选'));
      await tester.pumpAndSettle();
      expect(downloader.queuedIds, [601, 602]);
      expect(find.text('已下载 2 首歌曲'), findsOneWidget);
    });
  });
}
