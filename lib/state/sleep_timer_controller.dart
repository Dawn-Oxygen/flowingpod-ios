import 'dart:async';

import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 当前倍速；`1.0` 为正常速度。
final playbackSpeedProvider = NotifierProvider<PlaybackSpeedController, double>(
  PlaybackSpeedController.new,
);

class PlaybackSpeedController extends Notifier<double> {
  @override
  double build() => 1.0;

  Future<void> setSpeed(double speed) async {
    state = speed;
    await ref.read(audioServiceProvider).setSpeed(speed);
  }
}

/// 睡眠定时状态：`remaining == null && afterTrackId == null` 表示未开启。
class SleepTimerState {
  const SleepTimerState({this.remaining, this.afterTrackId});

  final Duration? remaining;

  /// 非空表示「播完当前这首歌后停止」，值为开始定时时的曲目 id。
  final String? afterTrackId;

  bool get isActive => remaining != null || afterTrackId != null;

  Duration get effectiveRemaining {
    final value = remaining ?? Duration.zero;
    return value < Duration.zero ? Duration.zero : value;
  }
}

final sleepTimerProvider = NotifierProvider<SleepTimerController, SleepTimerState>(
  SleepTimerController.new,
);

class SleepTimerController extends Notifier<SleepTimerState> {
  Timer? _ticker;

  @override
  SleepTimerState build() {
    ref.onDispose(() => _ticker?.cancel());
    return const SleepTimerState();
  }

  /// 定时 [minutes] 分钟后暂停播放。
  void startMinutes(int minutes) {
    _ticker?.cancel();
    state = SleepTimerState(remaining: Duration(minutes: minutes));
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  /// 当前曲目切走后暂停播放。
  void startAfterCurrentTrack() {
    final trackId = ref.read(playerStateProvider).currentTrack?.id;
    _ticker?.cancel();
    state = SleepTimerState(afterTrackId: trackId ?? '');
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void cancel() {
    _ticker?.cancel();
    _ticker = null;
    state = const SleepTimerState();
  }

  void _tick() {
    if (!ref.mounted) {
      _ticker?.cancel();
      return;
    }
    final afterId = state.afterTrackId;
    if (afterId != null) {
      final currentId = ref.read(playerStateProvider).currentTrack?.id;
      if (afterId.isEmpty || currentId != afterId) {
        unawaited(_pauseAndCancel());
      }
      return;
    }

    final next = (state.remaining ?? Duration.zero) - const Duration(seconds: 1);
    if (next <= Duration.zero) {
      unawaited(_pauseAndCancel());
    } else {
      state = SleepTimerState(remaining: next);
    }
  }

  Future<void> _pauseAndCancel() async {
    cancel();
    await ref.read(audioServiceProvider).pause();
  }
}
