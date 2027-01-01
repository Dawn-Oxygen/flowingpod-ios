import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/play_mode.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Reports a fixed queue so the mini player has something to show, without
/// touching the real audio service.
class _FakePlayer extends PlayerController {
  @override
  PlayerState build() => const PlayerState(
    queue: [
      MediaTrack(
        songId: 2,
        title: '正在播放的歌曲',
        artist: 'UP主',
        cover: '',
        duration: Duration(minutes: 3),
      ),
    ],
    currentIndex: 0,
    mode: PlayMode.listLoop,
    playing: true,
    duration: Duration(minutes: 3),
  );
}

Future<Widget> _wrap(
  Widget home, {
  PlayerController Function()? player,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      playerStateProvider.overrideWith(player ?? _FakePlayer.new),
      playbackPositionProvider.overrideWithValue(
        const AsyncValue.data(Duration(seconds: 30)),
      ),
    ],
    child: MaterialApp(home: home),
  );
}

void main() {
  testWidgets('PlayerScaffold docks the mini player below the content', (
    tester,
  ) async {
    await tester.pumpWidget(
      await _wrap(
        const PlayerScaffold(
          title: Text('某个页面'),
          body: Center(child: Text('页面内容')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Both the page content and the player bar are visible.
    expect(find.text('页面内容'), findsOneWidget);
    expect(find.text('正在播放的歌曲'), findsOneWidget);

    // The bar must be laid out below the content instead of covering it.
    final content = tester.getRect(find.text('页面内容'));
    final bar = tester.getRect(find.text('正在播放的歌曲'));
    expect(
      bar.top,
      greaterThanOrEqualTo(content.bottom),
      reason: '播放栏不应遮挡页面内容',
    );
  });

  testWidgets('the bar disappears again when the queue is cleared', (
    tester,
  ) async {
    await tester.pumpWidget(
      await _wrap(
        const PlayerScaffold(title: Text('页面'), body: SizedBox()),
        player: _EmptyPlayer.new,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('正在播放的歌曲'), findsNothing);
  });
}

/// Player that reports an empty queue.
class _EmptyPlayer extends PlayerController {
  @override
  PlayerState build() => const PlayerState();
}
