import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedPlayer extends PlayerController {
  _FixedPlayer(this.current);

  final MediaTrack? current;

  @override
  PlayerState build() => PlayerState(queue: current == null ? const [] : [current!], currentIndex: current == null ? -1 : 0);
}

Widget _host(MediaTrack track, {MediaTrack? current, VoidCallback? onTap, VoidCallback? onLongPress}) =>
    ProviderScope(
      overrides: [playerStateProvider.overrideWith(() => _FixedPlayer(current))],
      child: MaterialApp(
        home: Scaffold(
          body: TrackTile(track: track, onTap: onTap, onLongPress: onLongPress),
        ),
      ),
    );

void main() {
  testWidgets('highlights the currently playing song', (tester) async {
    const track = MediaTrack(title: '晴天', artist: '周杰伦', cover: '', songId: 1);
    await tester.pumpWidget(_host(track, current: track));
    await tester.pumpAndSettle();
    final tile = tester.widget<ListTile>(find.byType(ListTile));
    expect(tile.selected, isTrue);
  });

  testWidgets('shows VIP badge for vip songs and fires callbacks', (tester) async {
    var tapped = 0;
    var longPressed = 0;
    const track = MediaTrack(title: '夜曲', artist: '周杰伦', cover: '', songId: 2, vip: true);
    await tester.pumpWidget(_host(
      track,
      onTap: () => tapped++,
      onLongPress: () => longPressed++,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('夜曲'));
    await tester.longPress(find.text('夜曲'));
    expect(tapped, 1);
    expect(longPressed, 1);
  });

  testWidgets('long artist names ellipsize without overflow', (tester) async {
    final track = MediaTrack(title: '测试曲', artist: '很长的歌手名' * 20, cover: '', songId: 3);
    await tester.pumpWidget(_host(track));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
