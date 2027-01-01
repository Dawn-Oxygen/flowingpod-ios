import 'dart:convert';

import 'package:flowingpod/core/api/netease_client.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/play_mode.dart';
import 'package:flowingpod/core/models/player_state.dart';
import 'package:flowingpod/features/player/player_page.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _track = MediaTrack(
  songId: 2,
  title: '正在播放的歌曲',
  artist: 'UP主',
  cover: '',
  duration: Duration(minutes: 3),
);

const _neteaseTrack = MediaTrack(
  songId: 123,
  title: '网易云歌曲',
  artist: '歌手',
  cover: '',
  duration: Duration(minutes: 3),
);

/// Reports [_track] as the current queue entry without touching the audio
/// service.
class _FakePlayer extends PlayerController {
  @override
  PlayerState build() => const PlayerState(
    queue: [_track],
    currentIndex: 0,
    mode: PlayMode.listLoop,
    playing: true,
    duration: Duration(minutes: 3),
  );
}

/// Reports [_neteaseTrack] as the current queue entry.
class _FakeNeteasePlayer extends PlayerController {
  @override
  PlayerState build() => const PlayerState(
    queue: [_neteaseTrack],
    currentIndex: 0,
    mode: PlayMode.listLoop,
    playing: true,
    duration: Duration(minutes: 3),
  );
}

Future<void> _pumpPlayer(
  WidgetTester tester, {
  List<MediaTrack> localFavorites = const [],
  PlayerController Function()? player,
}) async {
  SharedPreferences.setMockInitialValues({
    if (localFavorites.isNotEmpty)
      'local_favorites_v1': jsonEncode([
        for (final track in localFavorites) track.toJson(),
      ]),
  });
  final prefs = await SharedPreferences.getInstance();
  final netease = await NeteaseClient.create(prefs);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        neteaseClientProvider.overrideWithValue(netease),
        playerStateProvider.overrideWith(player ?? _FakePlayer.new),
        playbackPositionProvider.overrideWithValue(
          const AsyncValue.data(Duration(seconds: 30)),
        ),
      ],
      child: const MaterialApp(home: PlayerPage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('signed-out player shows the local favourite as collected', (
    tester,
  ) async {
    await _pumpPlayer(tester, localFavorites: const [_track]);

    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);
  });

  testWidgets('signed-out player leaves an unknown track uncollected', (
    tester,
  ) async {
    await _pumpPlayer(tester);

    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
    expect(find.byIcon(Icons.favorite_rounded), findsNothing);
  });

  testWidgets('the favourite button sits inside the body, not the app bar', (
    tester,
  ) async {
    await _pumpPlayer(tester);

    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.favorite_border_rounded),
      ),
      findsNothing,
    );
    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
  });

  testWidgets('a NetEase song offers the sound quality picker', (tester) async {
    await _pumpPlayer(tester, player: _FakeNeteasePlayer.new);

    expect(find.byIcon(Icons.high_quality_rounded), findsOneWidget);
    expect(find.text('极高'), findsOneWidget);
  });

  testWidgets('the download action sits right of the quality picker', (
    tester,
  ) async {
    await _pumpPlayer(tester, player: _FakeNeteasePlayer.new);

    expect(find.byIcon(Icons.download_rounded), findsOneWidget);
    expect(
      tester.getCenter(find.byIcon(Icons.download_rounded)).dx,
      greaterThan(tester.getCenter(find.byIcon(Icons.high_quality_rounded)).dx),
    );
  });

}
