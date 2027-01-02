import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final hotSearchesProvider = FutureProvider<List<NeteaseHotSearchItem>>(
  (ref) => ref.watch(neteaseRepositoryProvider).fetchHotSearches(),
);

/// 默认搜索关键词（`/api/search/defaultkeyword/get`）。
final defaultSearchKeywordProvider = FutureProvider<String>(
  (ref) => ref.watch(neteaseRepositoryProvider).fetchDefaultSearchKeyword(),
);

/// Empty-query discovery view for the NetEase search tab: compact search
/// history chips on top, 搜索发现 keyword chips, then the ranked hot-search
/// list below (single scroll view).
class NeteaseEmptySearchView extends ConsumerWidget {
  const NeteaseEmptySearchView({
    super.key,
    required this.history,
    required this.onSelected,
    required this.onClearHistory,
  });

  final List<String> history;
  final ValueChanged<String> onSelected;
  final VoidCallback onClearHistory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final hot = ref.watch(hotSearchesProvider);
    final items = hot.asData?.value ?? const <NeteaseHotSearchItem>[];
    final discovery = items.take(8).toList();

    return ListView(
      children: [
        if (history.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '搜索历史',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('清空搜索历史'),
                        content: const Text('该操作会清空本机的搜索记录，要继续吗？'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(dialogContext).pop(false),
                            child: const Text('取消'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(dialogContext).pop(true),
                            child: const Text('清空'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) onClearHistory();
                  },
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: const Text('清空'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final keyword in history.take(12))
                  ActionChip(
                    label: Text(
                      keyword,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: () => onSelected(keyword),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (discovery.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Icon(
                  Icons.explore_outlined,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: 6),
                Text('搜索发现', style: Theme.of(context).textTheme.titleSmall),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final item in discovery)
                  ActionChip(
                    label: Text(
                      item.keyword,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: () => onSelected(item.keyword),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (items.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Icon(Icons.local_fire_department_rounded, size: 18, color: scheme.primary),
                const SizedBox(width: 6),
                Text('网易云热搜', style: Theme.of(context).textTheme.titleSmall),
              ],
            ),
          ),
          for (var i = 0; i < items.length; i++)
            ListTile(
              dense: true,
              leading: SizedBox(
                width: 28,
                child: Text(
                  '${i + 1}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: i < 3 ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              title: Text(
                items[i].keyword,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: items[i].score > 0
                  ? Text(
                      '${(items[i].score / 10000).toStringAsFixed(1)}万',
                      style: Theme.of(context).textTheme.labelSmall,
                    )
                  : null,
              onTap: () => onSelected(items[i].keyword),
            ),
        ],
      ],
    );
  }
}
