import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/song_lyric.dart';
import 'package:flowingpod/features/player/lyric_view.dart';
import 'package:flowingpod/state/lyric_provider.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SongLyric', () {
    test('parses LRC timestamps and sorts lines by time', () {
      final lyric = SongLyric.parse(
        lrc: '[00:02.00]第二句\n[00:00.50]第一句\n无效行',
        translation: '',
      );
      expect(lyric.lines, hasLength(2));
      expect(lyric.lines.first.time, const Duration(milliseconds: 500));
      expect(lyric.lines.first.text, '第一句');
    });

    test('merges translation onto matching LRC lines', () {
      final lyric = SongLyric.parse(
        lrc: '[00:01.00]hello\n[00:03.00]world',
        translation: '[00:01.10]你好\n[00:03.05]世界',
      );
      expect(lyric.lines[0].translation, '你好');
      expect(lyric.lines[1].translation, '世界');
    });

    test('parses YRC word timing and computes progress', () {
      final lyric = SongLyric.parse(
        lrc: '[00:01.00]你好世界',
        translation: '',
        yrc: '[1000,2000](1000,500,0)你好(1500,500,0)世界',
      );
      final line = lyric.lines.first;
      expect(line.hasWords, isTrue);
      expect(line.words, hasLength(2));
      expect(line.words.first.text, '你好');
      expect(
        line.words.first.progressAt(const Duration(milliseconds: 1250)),
        closeTo(0.5, 0.01),
      );
    });

    test('activeIndexAt tracks the current line with offset tolerance', () {
      final lyric = SongLyric.parse(
        lrc: '[00:01.00]a\n[00:02.00]b\n[00:03.00]c',
        translation: '',
      );
      expect(lyric.activeIndexAt(const Duration(milliseconds: 500)), -1);
      expect(lyric.activeIndexAt(const Duration(milliseconds: 1500)), 0);
      expect(lyric.activeIndexAt(const Duration(milliseconds: 2100)), 1);
    });
  });

  testWidgets('LyricView renders NetEase lyrics', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const track = MediaTrack(title: '歌', artist: '手', cover: '', songId: 42);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          neteaseLyricProvider(42).overrideWith(
            (ref) async => SongLyric.parse(
              lrc: '[00:00.00]第一行\n[00:01.00]第二行',
              translation: '',
            ),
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
    expect(find.textContaining('第一行'), findsWidgets);
  });
}
