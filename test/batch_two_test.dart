import 'dart:io';
import 'dart:typed_data';

import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/song_lyric.dart';
import 'package:flowingpod/features/player/lyric_poster_page.dart';
import 'package:flowingpod/features/player/lyric_view.dart';
import 'package:flowingpod/state/lyric_provider.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

SongLyric _sampleLyric([int count = 8]) => SongLyric(
  lines: [
    for (var i = 0; i < count; i++)
      LyricLine(
        time: Duration(seconds: i),
        text: '第$i句',
        translation: 'line $i',
      ),
  ],
);

Future<NetEaseTestContext> _context() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final netease = await NeteaseClient.create(prefs);
  return NetEaseTestContext(prefs, netease);
}

class NetEaseTestContext {
  NetEaseTestContext(this.prefs, this.netease);

  final SharedPreferences prefs;
  final NeteaseClient netease;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('selectPosterLyricLines', () {
    test('starts at the first line when nothing is playing', () {
      final lines = selectPosterLyricLines(_sampleLyric(), maxLines: 3);
      expect(lines.map((line) => line.text), ['第0句', '第1句', '第2句']);
    });

    test('centres the window around the active line', () {
      final lines = selectPosterLyricLines(
        _sampleLyric(),
        activeIndex: 5,
        maxLines: 5,
      );
      expect(lines.map((line) => line.text), [
        '第3句',
        '第4句',
        '第5句',
        '第6句',
        '第7句',
      ]);
    });

    test('clamps the window near the end so it stays full', () {
      final lines = selectPosterLyricLines(
        _sampleLyric(),
        activeIndex: 7,
        maxLines: 4,
      );
      expect(lines.map((line) => line.text), ['第4句', '第5句', '第6句', '第7句']);
    });

    test('keeps the active line visible at index zero', () {
      final lines = selectPosterLyricLines(
        _sampleLyric(),
        activeIndex: 0,
        maxLines: 2,
      );
      expect(lines.map((line) => line.text), ['第0句', '第1句']);
    });

    test('returns nothing for an empty lyric or non-positive maxLines', () {
      expect(selectPosterLyricLines(const SongLyric()), isEmpty);
      expect(selectPosterLyricLines(_sampleLyric(), maxLines: 0), isEmpty);
    });
  });

  group('poster file naming and saving', () {
    test('uses the song id, or local for entries without one', () {
      final now = DateTime.fromMillisecondsSinceEpoch(1700000000000);
      expect(
        posterFileName(songId: 123, now: now),
        'lyric_123_1700000000000.png',
      );
      expect(
        posterFileName(songId: 0, now: now),
        'lyric_local_1700000000000.png',
      );
    });

    test('savePosterBytes writes into a Posters folder', () async {
      final tempDir = await Directory.systemTemp.createTemp('fp_poster_save');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final bytes = Uint8List.fromList(const [137, 80, 78, 71, 13, 10, 26, 10]);

      final path = await savePosterBytes(
        bytes,
        songId: 9,
        now: DateTime.fromMillisecondsSinceEpoch(1700000000000),
        baseDirectory: tempDir,
      );

      expect(path, endsWith('lyric_9_1700000000000.png'));
      final file = File(path);
      expect(await file.exists(), isTrue);
      expect(await file.readAsBytes(), bytes);
      expect(
        file.parent.path,
        '${tempDir.path}${Platform.pathSeparator}Posters',
      );
    });
  });

  group('LyricPosterPage', () {
    testWidgets('renders track metadata and the lyric excerpt', (tester) async {
      const track = MediaTrack(
        songId: 77,
        title: '夜曲',
        artist: '周杰伦',
        cover: '',
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: LyricPosterPage(
              track: track,
              lyric: _sampleLyric(3),
              activeIndex: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('歌词海报'), findsOneWidget);
      expect(find.text('夜曲'), findsOneWidget);
      expect(find.text('周杰伦'), findsOneWidget);
      expect(find.text('第0句'), findsOneWidget);
      expect(find.text('第2句'), findsOneWidget);
      expect(find.text('line 1'), findsOneWidget);
      expect(find.text('保存图片'), findsOneWidget);
    });

    testWidgets('shows a placeholder when the song has no lyrics', (
      tester,
    ) async {
      const track = MediaTrack(
        songId: 5,
        title: '纯音乐',
        artist: '佚名',
        cover: '',
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: LyricPosterPage(track: track, lyric: const SongLyric()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('暂无歌词'), findsOneWidget);
      expect(find.text('纯音乐'), findsOneWidget);
    });

    testWidgets('loads lyrics through the provider when opened from a menu', (
      tester,
    ) async {
      const track = MediaTrack(
        songId: 88,
        title: '晴天',
        artist: '周杰伦',
        cover: '',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            neteaseLyricProvider(88).overrideWith((ref) async => _sampleLyric(2)),
          ],
          child: const MaterialApp(home: LyricPosterPage(track: track)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('晴天'), findsOneWidget);
      expect(find.text('第0句'), findsOneWidget);
      expect(find.text('第1句'), findsOneWidget);
    });
  });

  testWidgets('lyric view exposes the poster button and opens the poster', (
    tester,
  ) async {
    final ctx = await _context();
    const track = MediaTrack(songId: 42, title: '歌', artist: '手', cover: '');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(ctx.prefs),
          neteaseClientProvider.overrideWithValue(ctx.netease),
          neteaseLyricProvider(42).overrideWith(
            (ref) async =>
                SongLyric.parse(lrc: '[00:00.00]第一行\n[00:01.00]第二行'),
          ),
          playbackPositionProvider.overrideWithValue(
            const AsyncValue.data(Duration.zero),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LyricView(track: track, onExit: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('生成歌词海报'), findsOneWidget);
    await tester.tap(find.byTooltip('生成歌词海报'));
    await tester.pumpAndSettle();

    expect(find.text('歌词海报'), findsOneWidget);
    expect(find.text('第一行'), findsOneWidget);
    expect(find.text('保存图片'), findsOneWidget);
  });

  testWidgets('track action menu lists lyric poster generation', (
    tester,
  ) async {
    final ctx = await _context();
    const track = MediaTrack(
      songId: 303,
      title: '夜曲',
      artist: '周杰伦',
      cover: '',
      duration: Duration(minutes: 3),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(ctx.prefs),
          neteaseClientProvider.overrideWithValue(ctx.netease),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => showTrackActions(context, ref, track: track),
                child: const Text('打开菜单'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开菜单'));
    await tester.pumpAndSettle();

    expect(find.text('生成歌词海报'), findsOneWidget);
    expect(find.text('分享歌曲'), findsOneWidget);
  });
}
