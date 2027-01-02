import 'dart:async';

import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/song_lyric.dart';
import 'package:flowingpod/features/player/lyric_poster_page.dart';
import 'package:flowingpod/state/lyric_provider.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lyrics of the playing track, synced to playback.
///
/// NetEase songs show their LRC or YRC lyrics with translation.
///
/// Double-tapping a line seeks to it; tapping anywhere outside the lines exits
/// the view through [onExit].
class LyricView extends ConsumerWidget {
  const LyricView({
    super.key,
    required this.track,
    required this.onExit,
  });

  final MediaTrack track;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lyric = ref.watch(neteaseLyricProvider(track.songId));
    void retry() {
      ref.invalidate(neteaseLyricProvider(track.songId));
    }

    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onExit,
      child: lyric.when(
        loading: () => const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                error is ApiException ? error.message : '歌词加载失败',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: scheme.error),
              ),
              TextButton(
                onPressed: retry,
                child: const Text('重试'),
              ),
            ],
          ),
        ),
        data: (data) => data.isEmpty
            ? Center(
                child: Text(
                  '暂无歌词',
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              )
            : Stack(
                children: [
                  _SyncedLyrics(
                    key: ValueKey(track.id),
                    lyric: data,
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: _LyricToolsBar(track: track, lyric: data),
                  ),
                ],
              ),
      ),
    );
  }
}

class _SyncedLyrics extends ConsumerStatefulWidget {
  const _SyncedLyrics({super.key, required this.lyric});

  final SongLyric lyric;

  @override
  ConsumerState<_SyncedLyrics> createState() => _SyncedLyricsState();
}

class _SyncedLyricsState extends ConsumerState<_SyncedLyrics> {
  static const _resumeDelay = Duration(seconds: 3);

  final ScrollController _scroll = ScrollController();
  List<GlobalKey> _keys = const [];
  int? _revealedIndex;
  int _activeIndex = -1;
  Timer? _resumeTimer;
  bool _followPaused = false;

  @override
  void dispose() {
    _resumeTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _syncKeys() {
    final lines = widget.lyric.lines;
    if (_keys.length == lines.length) return;
    _keys = [for (var i = 0; i < lines.length; i++) GlobalKey()];
    _revealedIndex = null;
    _resumeTimer?.cancel();
    _resumeTimer = null;
    _followPaused = false;
  }

  void _reveal(int index) {
    if (!mounted || index < 0 || index >= _keys.length) return;
    final anchor = index > 0 ? index - 1 : index;
    final target = _keys[anchor].currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: 0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  /// Keeps the highlight in place while the user browses the lyrics, then
  /// scrolls back to it once they have stopped touching the list for a while.
  bool _onUserScroll(UserScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification.direction == ScrollDirection.idle) {
      if (_followPaused) _scheduleResume();
    } else {
      _followPaused = true;
      _resumeTimer?.cancel();
      _resumeTimer = null;
    }
    return false;
  }

  void _scheduleResume() {
    _resumeTimer?.cancel();
    _resumeTimer = Timer(_resumeDelay, () {
      _resumeTimer = null;
      if (!mounted) return;
      _followPaused = false;
      _revealedIndex = _activeIndex;
      _reveal(_activeIndex);
    });
  }

  @override
  Widget build(BuildContext context) {
    _syncKeys();
    final lines = widget.lyric.lines;
    final offsetMs = ref.watch(lyricOffsetProvider);
    final showTranslation = ref.watch(showLyricTranslationProvider);
    final showRomanization = ref.watch(showLyricRomanizationProvider);
    final fontScale = ref.watch(lyricFontScaleProvider);
    final activeIndex = ref.watch(
      playbackPositionProvider.select((position) {
        final value = position.value;
        return value == null
            ? -1
            : widget.lyric.activeIndexAt(
                value + Duration(milliseconds: offsetMs),
              );
      }),
    );
    _activeIndex = activeIndex;
    if (activeIndex != _revealedIndex) {
      _revealedIndex = activeIndex;
      if (!_followPaused) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(activeIndex));
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return NotificationListener<UserScrollNotification>(
          onNotification: _onUserScroll,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(24, 0, 24, constraints.maxHeight),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < lines.length; index++)
                  _LyricLineTile(
                    key: _keys[index],
                    line: lines[index],
                    active: index == activeIndex,
                    showTranslation: showTranslation,
                    showRomanization: showRomanization,
                    fontScale: fontScale,
                    onDoubleTap: () {
                      final ms =
                          lines[index].time.inMilliseconds - offsetMs;
                      ref
                          .read(playerStateProvider.notifier)
                          .seek(
                            Duration(milliseconds: ms < 0 ? 0 : ms),
                          );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LyricLineTile extends StatelessWidget {
  const _LyricLineTile({
    super.key,
    required this.line,
    required this.active,
    required this.showTranslation,
    required this.onDoubleTap,
    this.showRomanization = false,
    this.fontScale = 1.0,
  });

  final LyricLine line;
  final bool active;
  final bool showTranslation;
  final bool showRomanization;
  final VoidCallback onDoubleTap;
  final double fontScale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textStyle = theme.textTheme.headlineSmall?.copyWith(
      fontSize: (active ? 24 : 20) * fontScale,
      height: 1.4,
      color: active
          ? scheme.primary
          : scheme.onSurfaceVariant.withValues(alpha: 0.55),
      fontWeight: active ? FontWeight.w600 : FontWeight.normal,
    );
    final translationStyle = theme.textTheme.bodyLarge?.copyWith(
      fontSize: (active ? 16 : 14) * fontScale,
      height: 1.4,
      color: active
          ? scheme.primary.withValues(alpha: 0.85)
          : scheme.onSurfaceVariant.withValues(alpha: 0.45),
    );
    final romanizationStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: (active ? 15 : 13) * fontScale,
      height: 1.35,
      fontStyle: FontStyle.italic,
      color: active
          ? scheme.primary.withValues(alpha: 0.75)
          : scheme.onSurfaceVariant.withValues(alpha: 0.4),
    );
    final romanization = line.romanization;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Align(
        alignment: Alignment.centerLeft,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Absorbs single taps so they do not fall through to the exit handler.
          onTap: () {},
          onDoubleTap: onDoubleTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (active && line.hasWords)
                _ActiveWordText(
                  line: line,
                  baseStyle: textStyle!,
                )
              else
                Text(
                  line.text,
                  textAlign: TextAlign.left,
                  style: textStyle,
                ),
              if (showRomanization &&
                  romanization != null &&
                  romanization.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    romanization,
                    textAlign: TextAlign.left,
                    style: romanizationStyle,
                  ),
                ),
              if (showTranslation && line.translation != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    line.translation!,
                    textAlign: TextAlign.left,
                    style: translationStyle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Karaoke-style active line: only this line rebuilds as playback position ticks.
class _ActiveWordText extends ConsumerWidget {
  const _ActiveWordText({required this.line, required this.baseStyle});

  final LyricLine line;
  final TextStyle baseStyle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final offsetMs = ref.watch(lyricOffsetProvider);
    final position = ref.watch(
      playbackPositionProvider.select((p) => p.value ?? Duration.zero),
    ) + Duration(milliseconds: offsetMs);

    final dimColor = scheme.onSurfaceVariant.withValues(alpha: 0.45);
    final sungColor = baseStyle.color ?? scheme.primary;
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          for (final word in line.words)
            TextSpan(
              text: word.text,
              style: TextStyle(
                color: Color.lerp(dimColor, sungColor, word.progressAt(position)),
              ),
            ),
        ],
      ),
      textAlign: TextAlign.left,
    );
  }
}

/// Bottom-right overlay tools: lyric sync calibration and copy all lyrics.
class _LyricToolsBar extends ConsumerWidget {
  const _LyricToolsBar({required this.track, required this.lyric});

  final MediaTrack track;
  final SongLyric lyric;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: lyric.toPlainText()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制歌词'), duration: Duration(seconds: 2)),
    );
  }

  Future<void> _openOffsetSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _LyricOffsetSheet(),
    );
  }

  Future<void> _openFontSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _LyricFontSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offsetMs = ref.watch(lyricOffsetProvider);
    final showTranslation = ref.watch(showLyricTranslationProvider);
    final showRomanization = ref.watch(showLyricRomanizationProvider);
    final fontScale = ref.watch(lyricFontScaleProvider);
    final scheme = Theme.of(context).colorScheme;
    final compactButton = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );
    // Absorb taps so the surrounding player view does not close on tool clicks.
    return GestureDetector(
      onTap: () {},
      behavior: HitTestBehavior.opaque,
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(24),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => _openOffsetSheet(context),
              style: compactButton,
              child: Text(
                offsetMs == 0
                    ? '偏移校准'
                    : '偏移 ${(offsetMs / 1000).toStringAsFixed(1)}s',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            TextButton(
              onPressed: () => _openFontSheet(context),
              style: compactButton,
              child: Text(
                '字号 ${(fontScale * 100).round()}%',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            IconButton(
              tooltip: showTranslation ? '隐藏翻译' : '显示翻译',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.translate_rounded,
                size: 18,
                color: showTranslation ? scheme.primary : scheme.outline,
              ),
              onPressed: () => ref
                  .read(showLyricTranslationProvider.notifier)
                  .toggle(),
            ),
            IconButton(
              tooltip: showRomanization ? '隐藏音译' : '显示音译',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.record_voice_over_outlined,
                size: 18,
                color: showRomanization ? scheme.primary : scheme.outline,
              ),
              onPressed: () => ref
                  .read(showLyricRomanizationProvider.notifier)
                  .toggle(),
            ),
            IconButton(
              tooltip: '生成歌词海报',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.image_outlined, size: 18),
              onPressed: () => openLyricPoster(
                context,
                ref,
                track: track,
                lyric: lyric,
              ),
            ),
            IconButton(
              tooltip: '复制歌词',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.copy_all_outlined, size: 18),
              onPressed: () => _copy(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _LyricFontSheet extends ConsumerWidget {
  const _LyricFontSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scale = ref.watch(lyricFontScaleProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('歌词字号', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              '当前：${(scale * 100).round()}%',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Slider(
              value: scale,
              min: LyricFontScaleController.minScale,
              max: LyricFontScaleController.maxScale,
              divisions: 6,
              label: '${(scale * 100).round()}%',
              onChanged: (value) => ref
                  .read(lyricFontScaleProvider.notifier)
                  .setScale(value),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: (scale - LyricFontScaleController.defaultScale)
                              .abs() <
                          0.001
                      ? null
                      : () => ref.read(lyricFontScaleProvider.notifier).reset(),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('重置'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('完成'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LyricOffsetSheet extends ConsumerWidget {
  const _LyricOffsetSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ms = ref.watch(lyricOffsetProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('歌词偏移校准', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              ms == 0 ? '当前：0.0 秒' : '当前：${ms > 0 ? '+' : ''}${(ms / 1000).toStringAsFixed(1)} 秒（正值让歌词提前）',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Slider(
              value: ms.toDouble(),
              min: -5000,
              max: 5000,
              divisions: 20,
              label: '${(ms / 1000).toStringAsFixed(1)}s',
              onChanged: (value) => ref
                  .read(lyricOffsetProvider.notifier)
                  .setOffsetMs(value.round()),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: ms == 0
                      ? null
                      : () => ref.read(lyricOffsetProvider.notifier).reset(),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('重置'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('完成'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
