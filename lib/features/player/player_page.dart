import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:wmusic/core/models/media_track.dart';
import 'package:wmusic/core/models/netease_discovery.dart';
import 'package:wmusic/core/utils/formatters.dart';
import 'package:wmusic/data/services/download_service.dart';
import 'package:wmusic/features/player/lyric_view.dart';
import 'package:wmusic/features/discovery/comments_page.dart';
import 'package:wmusic/features/settings/effects_page.dart';
import 'package:wmusic/state/sleep_timer_controller.dart';
import 'package:wmusic/state/netease_library_controllers.dart';
import 'package:wmusic/state/player_controller.dart';
import 'package:wmusic/state/providers.dart';
import 'package:wmusic/state/settings_controller.dart';
import 'package:wmusic/widgets/cover_image.dart';
import 'package:wmusic/widgets/favorite_sheet.dart';
import 'package:wmusic/widgets/marquee_text.dart';
import 'package:wmusic/widgets/netease_quality_sheet.dart';
import 'package:wmusic/widgets/play_mode_button.dart';
import 'package:wmusic/widgets/playlist_sheet.dart';
import 'package:wmusic/widgets/storage_permission_dialog.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Full screen player: artwork, metadata and playback controls.
///
/// Tapping the artwork swaps it for the lyrics; tapping the blank space around
/// the lines brings the artwork back.
class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  bool _showLyric = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerStateProvider);
    final track = state.currentTrack;
    final controller = ref.read(playerStateProvider.notifier);
    final showLyric = _showLyric && track != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text(''),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        actions: [
          if (track != null)
            IconButton(
              tooltip: '评论',
              icon: const Icon(Icons.forum_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CommentsPage(
                    title: track.displayTitle,
                    type: CommentResourceType.song,
                    resourceId: track.songId,
                  ),
                ),
              ),
            ),
          const _SpeedMenu(),
          const _SleepTimerButton(),
        ],
      ),
      body: track == null
          ? const Center(child: Text('播放列表为空'))
          : SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compactLandscape =
                      constraints.maxWidth > constraints.maxHeight &&
                      constraints.maxHeight < 500;
                  if (compactLandscape) {
                    // 手机横屏：封面 / 歌词在左，歌名与播放控制居中在右。
                    final artSize = math
                        .max(
                          120.0,
                          math.min(
                            constraints.maxWidth * 0.32,
                            constraints.maxHeight - 96,
                          ),
                        )
                        .clamp(120.0, 360.0)
                        .toDouble();
                    return Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            switchInCurve: Curves.easeOut,
                            switchOutCurve: Curves.easeIn,
                            child: showLyric
                                ? LyricView(
                                    key: const ValueKey('lyric'),
                                    track: track,
                                    onExit: () =>
                                        setState(() => _showLyric = false),
                                  )
                                : Center(
                                    key: const ValueKey('cover'),
                                    child: Padding(
                                      padding: const EdgeInsets.all(20),
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => setState(
                                          () => _showLyric = true,
                                        ),
                                        child: _CoverArtwork(
                                          track: track,
                                          size: artSize,
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        Expanded(
                          flex: 6,
                          child: Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _TrackTitles(track: track),
                                  const SizedBox(height: 12),
                                  if (state.error != null)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        8,
                                        0,
                                        8,
                                        8,
                                      ),
                                      child: Text(
                                        state.error!,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.error,
                                        ),
                                      ),
                                    ),
                                  _PlayerActionBar(track: track),
                                  _SeekBar(duration: state.duration),
                                  const SizedBox(height: 8),
                                  _Controls(
                                    playing: state.playing,
                                    buffering: state.buffering,
                                    onToggle: controller.togglePlay,
                                    onPrevious: controller.previous,
                                    onNext: controller.next,
                                  ),
                                  const SizedBox(height: 12),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  final contentWidth = math.min(constraints.maxWidth, 560.0);
                  final artSize = math.max(
                    160.0,
                    math.min(contentWidth - 64, constraints.maxHeight * 0.42),
                  );
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        children: [
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              switchInCurve: Curves.easeOut,
                              switchOutCurve: Curves.easeIn,
                              child: showLyric
                                  ? LyricView(
                                      key: const ValueKey('lyric'),
                                      track: track,
                                      onExit: () =>
                                          setState(() => _showLyric = false),
                                    )
                                  : Column(
                                      key: const ValueKey('cover'),
                                      children: [
                                        const Spacer(),
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () => setState(
                                            () => _showLyric = true,
                                          ),
                                          child: _CoverArtwork(
                                            track: track,
                                            size: artSize,
                                          ),
                                        ),
                                        const SizedBox(height: 28),
                                        _TrackTitles(track: track),
                                        const Spacer(),
                                      ],
                                    ),
                            ),
                          ),
                          if (state.error != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                              child: Text(
                                state.error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          _PlayerActionBar(track: track),
                          _SeekBar(duration: state.duration),
                          const SizedBox(height: 8),
                          _Controls(
                            playing: state.playing,
                            buffering: state.buffering,
                            onToggle: controller.togglePlay,
                            onPrevious: controller.previous,
                            onNext: controller.next,
                          ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// 带阴影的方形封面。
class _CoverArtwork extends StatelessWidget {
  const _CoverArtwork({required this.track, required this.size});

  final MediaTrack track;
  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(28),
      boxShadow: [
        BoxShadow(
          color: Theme.of(context).colorScheme.shadow.withValues(alpha: 0.3),
          blurRadius: 32,
          offset: const Offset(0, 12),
        ),
      ],
    ),
    child: CoverImage(url: track.cover, size: size, radius: 28),
  );
}

/// 左对齐的歌名与歌手。
class _TrackTitles extends StatelessWidget {
  const _TrackTitles({required this.track});

  final MediaTrack track;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MarqueeText(
            text: track.displayTitle,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          MarqueeText(
            text: track.artist,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Secondary actions shown right above the progress bar: the equalizer with
/// the download action next to it, the favourite toggle and the sound-quality
/// picker of whichever service the entry comes from.
class _PlayerActionBar extends ConsumerStatefulWidget {
  const _PlayerActionBar({required this.track});

  final MediaTrack track;

  @override
  ConsumerState<_PlayerActionBar> createState() => _PlayerActionBarState();
}

class _PlayerActionBarState extends ConsumerState<_PlayerActionBar> {
  bool _downloading = false;

  Future<void> _download() async {
    if (_downloading) return;
    final track = widget.track;

    if (!await ensureStoragePermission(context)) return;
    if (!mounted) return;

    final quality = await NeteaseQualitySheet.showForDownload(
      context,
      track: track,
    );
    if (quality == null || !mounted) return;

    setState(() => _downloading = true);

    String message;
    try {
      final result = await ref
          .read(downloadServiceProvider)
          .enqueue(
            track,
            quality: quality,
            directory: ref.read(downloadDirectoryProvider),
          );
      message = Platform.isAndroid
          ? '已开始下载（${result.qualityLabel}），进度可在通知栏查看'
          : '已下载完成（${result.qualityLabel}），可在「已下载」中播放';
    } on DownloadException catch (error) {
      message = error.message;
    } catch (_) {
      message = '下载失败，请稍后重试';
    }

    if (!mounted) return;
    setState(() => _downloading = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final favoured = ref.watch(trackFavouredProvider(track));
    final neteaseQuality = ref.watch(neteaseQualityProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton.icon(
                onPressed: () =>
                    NeteaseQualitySheet.show(context, track: track),
                icon: const Icon(Icons.high_quality_rounded, size: 20),
                label: Text(neteaseQuality.label),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: '均衡器',
                icon: const Icon(Icons.equalizer_rounded),
                onPressed: () {
                  if (defaultTargetPlatform == TargetPlatform.iOS) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('均衡器与音效增强仅在 Android 平台可用'),
                      ),
                    );
                    return;
                  }
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const EffectsPage(),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: '下载',
                onPressed: _downloading ? null : _download,
                icon: _downloading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded),
              ),
              if (track.canFavorite)
                IconButton(
                  tooltip: favoured ? '已收藏' : '收藏',
                  icon: Icon(
                    favoured
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: favoured
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  onPressed: () =>
                      FavoriteSheet.toggle(context, ref, track: track),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.playing,
    required this.buffering,
    required this.onToggle,
    required this.onPrevious,
    required this.onNext,
  });

  final bool playing;
  final bool buffering;
  final VoidCallback onToggle;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        const PlayModeButton(iconSize: 26),
        IconButton(
          tooltip: '上一曲',
          iconSize: 40,
          onPressed: onPrevious,
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        SizedBox(
          width: 84,
          height: 84,
          child: IconButton.filled(
            tooltip: playing ? '暂停' : '播放',
            iconSize: 44,
            style: IconButton.styleFrom(
              shape: const CircleBorder(),
              minimumSize: const Size(84, 84),
            ),
            onPressed: onToggle,
            icon: buffering && !playing
                ? const SizedBox(
                    width: 30,
                    height: 30,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  )
                : Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: scheme.onPrimary,
                  ),
          ),
        ),
        IconButton(
          tooltip: '下一曲',
          iconSize: 40,
          onPressed: onNext,
          icon: const Icon(Icons.skip_next_rounded),
        ),
        IconButton(
          tooltip: '播放列表',
          iconSize: 26,
          onPressed: () => PlaylistSheet.show(context),
          icon: const Icon(Icons.queue_music_rounded),
        ),
      ],
    );
  }
}

class _SeekBar extends ConsumerStatefulWidget {
  const _SeekBar({required this.duration});

  final Duration duration;

  @override
  ConsumerState<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends ConsumerState<_SeekBar> {
  double? _dragSeconds;

  @override
  Widget build(BuildContext context) {
    final position = ref.watch(playbackPositionProvider).value ?? Duration.zero;
    final total = widget.duration.inSeconds.toDouble();
    final live = position.inSeconds
        .toDouble()
        .clamp(0.0, math.max(total, 0.0))
        .toDouble();
    final current = (_dragSeconds ?? live)
        .clamp(0.0, math.max(total, 0.0))
        .toDouble();
    final label = Duration(seconds: current.round());

    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            trackShape: const RoundedRectSliderTrackShape(),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
          ),
          child: Slider(
            value: total > 0 ? current : 0,
            max: total > 0 ? total : 1,
            onChanged: total > 0
                ? (value) => setState(() => _dragSeconds = value)
                : null,
            onChangeEnd: (value) async {
              await ref
                  .read(playerStateProvider.notifier)
                  .seek(Duration(seconds: value.round()));
              if (mounted) setState(() => _dragSeconds = null);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(Formatters.duration(label)),
              Text(Formatters.duration(widget.duration)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Playback speed picker shown in the player app bar.
class _SpeedMenu extends ConsumerWidget {
  const _SpeedMenu();

  static const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  String _label(double value) =>
      value == value.roundToDouble() ? '${value.toInt()}.0x' : '${value}x';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speed = ref.watch(playbackSpeedProvider);
    return PopupMenuButton<double>(
      tooltip: '倍速',
      initialValue: speed,
      onSelected: (value) =>
          ref.read(playbackSpeedProvider.notifier).setSpeed(value),
      itemBuilder: (context) => [
        for (final value in speeds)
          CheckedPopupMenuItem<double>(
            value: value,
            checked: value == speed,
            child: Text(_label(value)),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Center(
          child: Text(
            _label(speed),
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _SleepTimerButton extends ConsumerWidget {
  const _SleepTimerButton();

  String _formatRemaining(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds % 60;
    if (minutes == 0) return '不到 1 分钟';
    return seconds > 0 ? '$minutes 分 $seconds 秒' : '$minutes 分钟';
  }

  Future<void> _openSheet(BuildContext context, WidgetRef ref) async {
    final state = ref.read(sleepTimerProvider);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (state.isActive)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  state.afterTrackId != null
                      ? '当前已开启：播完本曲后停止'
                      : '当前剩余 ${_formatRemaining(state.effectiveRemaining)}',
                ),
              ),
            for (final minutes in [15, 30, 45, 60])
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text('$minutes 分钟后停止'),
                onTap: () {
                  ref.read(sleepTimerProvider.notifier).startMinutes(minutes);
                  Navigator.of(sheetContext).pop();
                },
              ),
            ListTile(
              leading: const Icon(Icons.music_note_outlined),
              title: const Text('播完当前曲目后停止'),
              onTap: () {
                ref.read(sleepTimerProvider.notifier).startAfterCurrentTrack();
                Navigator.of(sheetContext).pop();
              },
            ),
            if (state.isActive)
              ListTile(
                leading: const Icon(Icons.timer_off_outlined),
                title: const Text('取消定时'),
                onTap: () {
                  ref.read(sleepTimerProvider.notifier).cancel();
                  Navigator.of(sheetContext).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sleepTimerProvider);
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: state.isActive ? '睡眠定时（进行中）' : '睡眠定时',
      icon: Icon(
        state.isActive ? Icons.bedtime_rounded : Icons.bedtime_outlined,
        color: state.isActive ? scheme.primary : null,
      ),
      onPressed: () => _openSheet(context, ref),
    );
  }
}
