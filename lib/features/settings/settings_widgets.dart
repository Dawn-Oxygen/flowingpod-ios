import 'package:material_ui/material_ui.dart';

/// Group heading used by every settings page: a full-bleed separator plus a
/// primary-coloured label, matching md3Music's grouped settings style.
class SettingsGroupHeading extends StatelessWidget {
  const SettingsGroupHeading(this.title, {super.key, this.first = false});

  final String title;

  /// The first heading on a page draws no separator above it.
  final bool first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first)
          Divider(
            height: 1,
            thickness: 1,
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, first ? 16 : 20, 16, 8),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Navigation row shared by the overview and category pages: icon, title and
/// a trailing chevron.
class SettingsNavTile extends StatelessWidget {
  const SettingsNavTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.emphasized = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  /// Overview entries use a slightly larger title, like md3Music.
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final subtitleText = subtitle;
    return ListTile(
      minTileHeight: emphasized ? 64 : null,
      leading: Icon(icon, color: colors.primary),
      title: Text(
        title,
        style: emphasized
            ? theme.textTheme.titleMedium?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              )
            : theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: subtitleText == null ? null : Text(subtitleText),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: colors.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}

/// Slider row with the current value in a fixed-width slot, so the track never
/// shifts while dragging. Modelled after md3Music's settings slider row.
class SettingsSliderRow extends StatelessWidget {
  const SettingsSliderRow({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    this.divisions,
    this.subtitle,
    this.onChanged,
  });

  final IconData icon;
  final String title;
  final double value;
  final double min;
  final double max;

  /// Formatted current value, e.g. `100%` or `+200 ms`.
  final String label;

  final int? divisions;
  final String? subtitle;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final subtitleText = subtitle;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: colors.primary, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SizedBox(
                width: 72,
                child: Text(
                  label,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisions,
            label: label,
            onChanged: onChanged,
          ),
          if (subtitleText != null)
            Padding(
              padding: const EdgeInsets.only(left: 32, bottom: 6),
              child: Text(
                subtitleText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
