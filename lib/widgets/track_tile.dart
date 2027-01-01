import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/track_vip_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Row used by every list that shows playable content.
///
/// The row finds the entry playing right now on its own and marks it with the
/// same highlight the queue sheet uses.
class TrackTile extends ConsumerWidget {
  const TrackTile({
    super.key,
    required this.track,
    this.onTap,
    this.onLongPress,
    this.trailing,
    this.subtitle,
    this.showCover = true,
    this.leading,
    this.maxLines = 2,
  });

  final MediaTrack track;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;
  final String? subtitle;
  final bool showCover;

  final Widget? leading;
  final int maxLines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isCurrent =
        ref.watch(
          playerStateProvider.select((state) => state.currentTrack?.id),
        ) ==
        track.id;
    // The row brings its own [Material] so the selected colour is painted on a
    // material that moves with the tile. Painted on the page's material it
    // stays at the stale position when the surrounding list reflows.
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        onTap: onTap,
        onLongPress: onLongPress,
        selected: isCurrent,
        selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.35),
        leading:
            leading ??
            (showCover ? CoverImage(url: track.cover, size: 52) : null),
        title: Text(
          track.displayTitle,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
            color: isCurrent ? scheme.primary : null,
          ),
        ),
        subtitle: Row(
          children: [
            if (track.vip) ...[
              const TrackVipBadge(),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                subtitle ?? _defaultSubtitle(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        trailing: trailing,
      ),
    );
  }

  String _defaultSubtitle() {
    final buffer = StringBuffer(track.artist);
    if (track.duration > Duration.zero) {
      buffer.write(' · ${Formatters.duration(track.duration)}');
    }
    if (track.playCount > 0) {
      buffer.write(' · ${Formatters.count(track.playCount)}播放');
    }
    return buffer.toString();
  }
}
