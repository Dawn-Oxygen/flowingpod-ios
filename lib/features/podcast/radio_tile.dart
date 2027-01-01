import 'package:flowingpod/core/models/netease_radio.dart';
import 'package:flowingpod/features/podcast/radio_detail_page.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:material_ui/material_ui.dart';

/// List row for a DJ radio; opens its detail page.
class RadioTile extends StatelessWidget {
  const RadioTile({super.key, required this.radio, this.onTap});

  final NeteaseRadio radio;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (radio.djName.isNotEmpty) radio.djName,
      if (radio.programCount > 0) '${radio.programCount} 期',
    ];
    return ListTile(
      leading: CoverImage(url: radio.coverUrl, size: 56, radius: 12),
      title: Text(radio.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: parts.isEmpty
          ? null
          : Text(parts.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap:
          onTap ??
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  RadioDetailPage(radioId: radio.id, initial: radio),
            ),
          ),
    );
  }
}
