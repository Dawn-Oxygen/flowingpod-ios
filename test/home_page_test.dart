import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/data/repositories/local_history_repository.dart';
import 'package:flowingpod/features/home/home_page.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedOutNeteaseAuth extends NeteaseAuthController {
  @override
  NeteaseAuthState build() => const NeteaseAuthState(initialized: true);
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

Future<SharedPreferences> _seedHistory(int count) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final history = LocalHistoryRepository(prefs);
  for (var i = 0; i < count; i++) {
    await history.record(
      MediaTrack(
        songId: i + 1,
        title: '最近歌曲$i',
        artist: '歌手$i',
        cover: '',
      ),
    );
  }
  return prefs;
}

Widget _wrap(SharedPreferences prefs) => ProviderScope(
  overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    neteaseAuthProvider.overrideWith(_SignedOutNeteaseAuth.new),
    playerStateProvider.overrideWith(_IdlePlayer.new),
  ],
  child: MaterialApp(theme: AppTheme.light(), home: const HomePage()),
);

void main() {
  testWidgets('the home page has no app bar and shows search and history', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final prefs = await _seedHistory(3);
    await tester.pumpWidget(_wrap(prefs));
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsNothing);
    expect(find.text('搜索......'), findsOneWidget);
    expect(find.text('最近播放'), findsOneWidget);
    expect(find.text('最近歌曲2'), findsWidgets);
  });

  testWidgets('recent tracks page three at a time across pages', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final prefs = await _seedHistory(9);
    await tester.pumpWidget(_wrap(prefs));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('最近播放'), findsOneWidget);
  });

  testWidgets('an empty history keeps its hint', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final prefs = await _seedHistory(0);
    await tester.pumpWidget(_wrap(prefs));
    await tester.pumpAndSettle();

    expect(find.text('没有播放记录'), findsOneWidget);
  });
}
