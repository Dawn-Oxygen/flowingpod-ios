import 'package:wmusic/core/models/app_theme_mode.dart';
import 'package:wmusic/core/models/netease_quality.dart';
import 'package:wmusic/core/utils/formatters.dart';
import 'package:wmusic/core/utils/storage_paths.dart';
import 'package:wmusic/data/repositories/settings_repository.dart';
import 'package:wmusic/data/services/storage_bridge.dart';
import 'package:wmusic/features/login/accounts_page.dart';
import 'package:wmusic/features/settings/about_page.dart';
import 'package:wmusic/state/cache_controller.dart';
import 'package:wmusic/state/settings_controller.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Settings categories, reachable from 我的.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String _query = '';

  static const List<_SettingsEntry> _entries = [
    _SettingsEntry(
      icon: Icons.manage_accounts_outlined,
      title: '账号管理',
      subtitle: '密码 / Cookie 登录与多账号切换',
      page: AccountsPage(),
    ),
    _SettingsEntry(
      icon: Icons.play_circle_outline_rounded,
      title: '播放',
      page: _PlaybackSettingsPage(),
    ),
    _SettingsEntry(
      icon: Icons.palette_outlined,
      title: '显示',
      page: _DisplaySettingsPage(),
    ),
    _SettingsEntry(
      icon: Icons.folder_outlined,
      title: '下载与缓存',
      page: _DownloadSettingsPage(),
    ),
    _SettingsEntry(
      icon: Icons.privacy_tip_outlined,
      title: '隐私',
      page: _PrivacySettingsPage(),
    ),
    _SettingsEntry(
      icon: Icons.info_outline_rounded,
      title: '关于',
      page: AboutPage(),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final visible = query.isEmpty
        ? _entries
        : _entries
              .where(
                (e) =>
                    e.title.toLowerCase().contains(query) ||
                    (e.subtitle?.toLowerCase().contains(query) ?? false),
              )
              .toList();
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: '搜索设置',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                filled: true,
                fillColor: scheme.surfaceContainerHighest,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
      ),
      body: visible.isEmpty
          ? const Center(child: Text('没有匹配的设置项'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                for (var i = 0; i < visible.length; i++)
                  Padding(
                    padding: EdgeInsets.only(bottom: i == visible.length - 1 ? 0 : 12),
                    child: _SettingsCard(
                      entry: visible[i],
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => visible[i].page),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// MD3 grouped setting row: a rounded tonal card holding one entry.
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.entry, required this.onTap});

  final _SettingsEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(entry.icon, color: scheme.onSecondaryContainer),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (entry.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        entry.subtitle!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsEntry {
  const _SettingsEntry({
    required this.icon,
    required this.title,
    required this.page,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget page;
}

class _PlaybackSettingsPage extends ConsumerWidget {
  const _PlaybackSettingsPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final autoOpenPlayer = ref.watch(autoOpenPlayerProvider);
    final volumeLeveling = ref.watch(volumeLevelingProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('播放')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.play_circle_outline_rounded),
            title: const Text('点击曲目后自动打开播放器'),
            value: autoOpenPlayer,
            onChanged: (value) =>
                ref.read(autoOpenPlayerProvider.notifier).setEnabled(value),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.graphic_eq_rounded),
            title: const Text('音量均衡'),
            subtitle: Text(
              defaultTargetPlatform == TargetPlatform.iOS
                  ? '当前平台暂不支持原生音效处理，开关不会生效'
                  : '播放不同内容时保持响度一致',
            ),
            value: volumeLeveling,
            onChanged: (value) =>
                ref.read(volumeLevelingProvider.notifier).setEnabled(value),
          ),
        ],
      ),
    );
  }
}

class _DisplaySettingsPage extends ConsumerWidget {
  const _DisplaySettingsPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final dynamicColor = ref.watch(dynamicColorProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('显示')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            leading: const Icon(Icons.dark_mode_outlined),
            title: const Text('显示模式'),
            trailing: DropdownButtonHideUnderline(
              child: DropdownButton<AppThemeMode>(
                value: themeMode,
                borderRadius: BorderRadius.circular(12),
                onChanged: (mode) {
                  if (mode != null) {
                    ref.read(themeModeProvider.notifier).setMode(mode);
                  }
                },
                items: [
                  for (final mode in AppThemeMode.values)
                    DropdownMenuItem<AppThemeMode>(
                      value: mode,
                      child: Text(mode.label),
                    ),
                ],
              ),
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.palette_outlined),
            title: const Text('动态取色'),
            subtitle: const Text('跟随系统壁纸或强调色生成主题配色'),
            value: dynamicColor,
            onChanged: (value) =>
                ref.read(dynamicColorProvider.notifier).setEnabled(value),
          ),
        ],
      ),
    );
  }
}

class _PrivacySettingsPage extends ConsumerWidget {
  const _PrivacySettingsPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recordSearchHistory = ref.watch(recordSearchHistoryProvider);
    final recordPlayHistory = ref.watch(recordPlayHistoryProvider);
    final neteaseSearchAccount = ref.watch(neteaseSearchAccountProvider);
    final neteasePlaybackAccount = ref.watch(neteasePlaybackAccountProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('隐私')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const _SettingsSectionHeader('本地'),
          SwitchListTile(
            secondary: const Icon(Icons.search_rounded),
            title: const Text('记录搜索历史'),
            subtitle: const Text('在搜索页保存输入过的关键词'),
            value: recordSearchHistory,
            onChanged: (value) => ref
                .read(recordSearchHistoryProvider.notifier)
                .setEnabled(value),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.history_rounded),
            title: const Text('记录播放历史'),
            subtitle: const Text('在本机保存最近播放的曲目'),
            value: recordPlayHistory,
            onChanged: (value) =>
                ref.read(recordPlayHistoryProvider.notifier).setEnabled(value),
          ),
          const _SettingsSectionHeader('网易云音乐'),
          SwitchListTile(
            secondary: const Icon(Icons.manage_search_rounded),
            title: const Text('搜索时携带账号信息'),
            subtitle: const Text('关闭后搜索请求以匿名身份发送'),
            value: neteaseSearchAccount,
            onChanged: (value) => ref
                .read(neteaseSearchAccountProvider.notifier)
                .setEnabled(value),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.play_circle_outline_rounded),
            title: const Text('播放时携带账号信息'),
            subtitle: const Text('关闭后解析播放地址以匿名身份发送'),
            value: neteasePlaybackAccount,
            onChanged: (value) => ref
                .read(neteasePlaybackAccountProvider.notifier)
                .setEnabled(value),
          ),
        ],
      ),
    );
  }
}

class _SettingsSectionHeader extends StatelessWidget {
  const _SettingsSectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _DownloadSettingsPage extends ConsumerWidget {
  const _DownloadSettingsPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloadDirectory = ref.watch(downloadDirectoryProvider);
    final downloadQuality = ref.watch(downloadQualityProvider);
    final cache = ref.watch(audioCacheStatusProvider);
    final cacheStatus = cache.value;
    final cacheUsedLabel = cacheStatus == null && cache.isLoading
        ? '计算中…'
        : Formatters.bytes(cacheStatus?.usedBytes ?? 0);
    final cacheLimitMb =
        cacheStatus?.limitMb ?? SettingsRepository.defaultAudioCacheLimitMb;

    return Scaffold(
      appBar: AppBar(title: const Text('下载与缓存')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            leading: const Icon(Icons.high_quality_rounded),
            title: const Text('下载音质'),
            subtitle: const Text('歌单批量下载与下载面板默认使用的音质'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(downloadQuality.label),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
            onTap: () => _pickDownloadQuality(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: const Text('下载路径'),
            subtitle: Text(
              downloadDirectory ?? StoragePaths.defaultMusicDirectory,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: defaultTargetPlatform == TargetPlatform.iOS
                ? null
                : const Icon(Icons.chevron_right_rounded),
            onTap: () {
              if (defaultTargetPlatform == TargetPlatform.iOS) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('iOS 下载文件保存在「文件」App 的 Wmusic/Music 目录，无需设置'),
                  ),
                );
                return;
              }
              _pickDownloadDirectory(context, ref);
            },
          ),
          ListTile(
            leading: const Icon(Icons.sd_storage_outlined),
            title: const Text('缓存占用'),
            subtitle: Text(cacheUsedLabel),
            trailing: TextButton(
              onPressed: () => _clearCache(context, ref),
              child: const Text('清除'),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.data_usage_rounded),
            title: const Text('最大缓存大小'),
            subtitle: Text(_formatCacheLimit(cacheLimitMb)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _editCacheLimit(context, ref, cacheLimitMb),
          ),
        ],
      ),
    );
  }
}

Future<void> _pickDownloadQuality(BuildContext context, WidgetRef ref) async {
  final current = ref.read(downloadQualityProvider);
  final selected = await showModalBottomSheet<NeteaseQuality>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                '下载音质',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final quality in NeteaseQuality.values)
              ListTile(
                title: Text(quality.label),
                trailing: quality == current
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(sheetContext).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(quality),
              ),
          ],
        ),
      ),
    ),
  );
  if (selected == null || !context.mounted) return;
  await ref.read(downloadQualityProvider.notifier).setQuality(selected);
  if (!context.mounted) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text('下载音质已设为${selected.label}')));
}

Future<void> _pickDownloadDirectory(BuildContext context, WidgetRef ref) async {
  final selected = await StorageBridge.pickDirectory();
  if (selected == null || selected.isEmpty) return;
  await ref.read(downloadDirectoryProvider.notifier).setDirectory(selected);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('下载路径已更新')));
}

String _formatCacheLimit(int megabytes) => megabytes >= 1024
    ? '${(megabytes / 1024).toStringAsFixed(megabytes % 1024 == 0 ? 0 : 1)} GB'
    : '$megabytes MB';

Future<void> _editCacheLimit(
  BuildContext context,
  WidgetRef ref,
  int current,
) async {
  var value = current.clamp(
    SettingsRepository.minAudioCacheLimitMb,
    SettingsRepository.maxAudioCacheLimitMb,
  );
  final selected = await showDialog<int>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('最大缓存大小'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_formatCacheLimit(value)),
            Slider(
              value: value.toDouble(),
              min: SettingsRepository.minAudioCacheLimitMb.toDouble(),
              max: SettingsRepository.maxAudioCacheLimitMb.toDouble(),
              divisions:
                  (SettingsRepository.maxAudioCacheLimitMb -
                      SettingsRepository.minAudioCacheLimitMb) ~/
                  128,
              label: _formatCacheLimit(value),
              onChanged: (next) => setState(() => value = next.round()),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(value),
            child: const Text('确定'),
          ),
        ],
      ),
    ),
  );
  if (selected == null || selected == current) return;
  await ref.read(audioCacheStatusProvider.notifier).setLimitMb(selected);
}

Future<void> _clearCache(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('清除缓存'),
      content: const Text('播放缓存将被删除。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('清除'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  await ref.read(audioCacheStatusProvider.notifier).clear();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('缓存已清除')));
}
