import 'package:wmusic/core/models/app_theme_mode.dart';
import 'package:wmusic/core/models/netease_quality.dart';
import 'package:wmusic/core/models/theme_seed.dart';
import 'package:wmusic/core/utils/formatters.dart';
import 'package:wmusic/core/utils/storage_paths.dart';
import 'package:wmusic/data/repositories/settings_repository.dart';
import 'package:wmusic/data/services/storage_bridge.dart';
import 'package:wmusic/features/login/accounts_page.dart';
import 'package:wmusic/features/settings/about_page.dart';
import 'package:wmusic/features/settings/effects_page.dart';
import 'package:wmusic/features/settings/settings_widgets.dart';
import 'package:wmusic/state/cache_controller.dart';
import 'package:wmusic/state/lyric_provider.dart';
import 'package:wmusic/state/settings_controller.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Overview grouping, inspired by md3Music's grouped settings overview.
enum _SettingsGroup {
  main('播放与显示'),
  app('应用与数据');

  const _SettingsGroup(this.label);

  final String label;
}

/// Third-level settings page inside a category.
class _SettingsSubpage {
  const _SettingsSubpage({
    required this.title,
    required this.icon,
    required this.builder,
  });

  final String title;
  final IconData icon;
  final List<Widget> Function(BuildContext context, WidgetRef ref) builder;
}

/// Category page: either owned inline content plus subpage entries, or a
/// dedicated page ([pageBuilder]) pushed as its own route.
class _SettingsCategory {
  const _SettingsCategory({
    required this.title,
    required this.icon,
    required this.group,
    this.content,
    this.subpages = const [],
    this.pageBuilder,
  });

  final String title;
  final IconData icon;
  final _SettingsGroup group;
  final List<Widget> Function(BuildContext context, WidgetRef ref)? content;
  final List<_SettingsSubpage> subpages;
  final WidgetBuilder? pageBuilder;

  _SettingsSubpage? subpageNamed(String? title) {
    if (title == null) return null;
    for (final subpage in subpages) {
      if (subpage.title == title) return subpage;
    }
    return null;
  }
}

/// One searchable setting entry pointing at a category and optional subpage.
class _SearchEntry {
  const _SearchEntry(
    this.label,
    this.category, {
    this.subpage,
    this.keywords = '',
  });

  final String label;
  final String category;
  final String? subpage;
  final String keywords;
}

const List<_SearchEntry> _searchIndex = [
  _SearchEntry('自动打开播放器', '播放', keywords: '播放器 点击 曲目'),
  _SearchEntry('音量均衡', '播放', keywords: '响度 音量'),
  _SearchEntry('均衡器与音效', '播放', keywords: '音效 均衡器 EQ 响度'),
  _SearchEntry(
    '播放音质',
    '播放',
    subpage: '播放音质',
    keywords: '音质 标准 极高 无损 臻音 母带 环绕',
  ),
  _SearchEntry(
    '歌词显示与同步',
    '播放',
    subpage: '歌词显示与同步',
    keywords: '歌词',
  ),
  _SearchEntry(
    '歌词翻译',
    '播放',
    subpage: '歌词显示与同步',
    keywords: '翻译 译文',
  ),
  _SearchEntry(
    '歌词音译',
    '播放',
    subpage: '歌词显示与同步',
    keywords: '音译 罗马音',
  ),
  _SearchEntry(
    '歌词字号',
    '播放',
    subpage: '歌词显示与同步',
    keywords: '字号 大小 字体',
  ),
  _SearchEntry(
    '歌词偏移',
    '播放',
    subpage: '歌词显示与同步',
    keywords: '偏移 同步 延迟',
  ),
  _SearchEntry('显示模式', '显示', keywords: '主题 深色 浅色 夜间 亮度'),
  _SearchEntry('动态取色', '显示', keywords: '壁纸 配色'),
  _SearchEntry('主题色', '显示', keywords: '颜色 配色 品牌蓝'),
  _SearchEntry('下载音质', '下载与缓存', keywords: '无损 极高 标准'),
  _SearchEntry('下载路径', '下载与缓存', keywords: '目录 存储 文件夹'),
  _SearchEntry('缓存占用', '下载与缓存', keywords: '清除 缓存 空间'),
  _SearchEntry('最大缓存大小', '下载与缓存', keywords: '缓存 上限'),
  _SearchEntry('记录搜索历史', '隐私', keywords: '隐私 历史'),
  _SearchEntry('记录播放历史', '隐私', keywords: '隐私 历史'),
  _SearchEntry('搜索时携带账号信息', '隐私', keywords: '隐私 账号 cookie'),
  _SearchEntry('播放时携带账号信息', '隐私', keywords: '隐私 账号 播放地址'),
  _SearchEntry('账号管理', '账号管理', keywords: '登录 账号 切换 cookie'),
  _SearchEntry('关于', '关于', keywords: '版本 更新 开发者 仓库 开源'),
  _SearchEntry('还原所有设置', '关于', keywords: '重置 恢复默认 默认'),
];

/// md3Music-style settings: a grouped overview with search and recent visits,
/// category pages and third-level subpages, all inside one route.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

Widget _accountsPage(BuildContext context) => const AccountsPage();

Widget _aboutPage(BuildContext context) => const AboutPage();

const List<_SettingsCategory> _categories = [
  _SettingsCategory(
    title: '播放',
    icon: Icons.play_circle_outline_rounded,
    group: _SettingsGroup.main,
    content: _playbackContent,
    subpages: [
      _SettingsSubpage(
        title: '播放音质',
        icon: Icons.high_quality_rounded,
        builder: _qualityContent,
      ),
      _SettingsSubpage(
        title: '歌词显示与同步',
        icon: Icons.record_voice_over_outlined,
        builder: _lyricContent,
      ),
    ],
  ),
  _SettingsCategory(
    title: '显示',
    icon: Icons.palette_outlined,
    group: _SettingsGroup.main,
    content: _displayContent,
  ),
  _SettingsCategory(
    title: '下载与缓存',
    icon: Icons.folder_outlined,
    group: _SettingsGroup.app,
    content: _downloadContent,
  ),
  _SettingsCategory(
    title: '隐私',
    icon: Icons.privacy_tip_outlined,
    group: _SettingsGroup.app,
    content: _privacyContent,
  ),
  _SettingsCategory(
    title: '账号管理',
    icon: Icons.manage_accounts_outlined,
    group: _SettingsGroup.app,
    pageBuilder: _accountsPage,
  ),
  _SettingsCategory(
    title: '关于',
    icon: Icons.info_outline_rounded,
    group: _SettingsGroup.app,
    pageBuilder: _aboutPage,
  ),
];

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String? _categoryTitle;
  String? _subpageTitle;
  final List<_SearchEntry> _recent = [];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static _SettingsCategory? _findCategory(
    List<_SettingsCategory> categories,
    String? title,
  ) {
    if (title == null) return null;
    for (final category in categories) {
      if (category.title == title) return category;
    }
    return null;
  }

  void _remember(_SearchEntry entry) {
    _recent.removeWhere(
      (e) =>
          e.label == entry.label &&
          e.category == entry.category &&
          e.subpage == entry.subpage,
    );
    _recent.insert(0, entry);
    if (_recent.length > 5) _recent.removeRange(5, _recent.length);
  }

  void _openCategory(_SettingsCategory category) {
    final pageBuilder = category.pageBuilder;
    if (pageBuilder != null) {
      setState(() => _remember(_SearchEntry(category.title, category.title)));
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: pageBuilder));
      return;
    }
    setState(() {
      _remember(_SearchEntry(category.title, category.title));
      _categoryTitle = category.title;
      _subpageTitle = null;
    });
  }

  void _openSubpage(String categoryTitle, String title) {
    setState(() {
      _remember(_SearchEntry(title, categoryTitle, subpage: title));
      _categoryTitle = categoryTitle;
      _subpageTitle = title;
    });
  }

  void _goBack() {
    setState(() {
      if (_subpageTitle != null) {
        _subpageTitle = null;
      } else {
        _categoryTitle = null;
      }
    });
  }

  void _openSearchEntry(_SearchEntry entry) {
    final category = _findCategory(_categories, entry.category);
    if (category == null) return;
    _searchController.clear();
    _query = '';
    final pageBuilder = category.pageBuilder;
    if (pageBuilder != null) {
      setState(() => _remember(entry));
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: pageBuilder));
      return;
    }
    final subpage = category.subpageNamed(entry.subpage);
    setState(() {
      _remember(entry);
      _categoryTitle = category.title;
      _subpageTitle = subpage?.title;
    });
  }

  @override
  Widget build(BuildContext context) {
    final category = _findCategory(_categories, _categoryTitle);
    final subpage = category?.subpageNamed(_subpageTitle);
    return PopScope(
      canPop: _categoryTitle == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _categoryTitle == null
              ? null
              : IconButton(
                  tooltip: '返回',
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: _goBack,
                ),
          title: Text(
            subpage?.title ?? category?.title ?? '设置',
          ),
        ),
        body: category == null
            ? _buildOverview(context, _categories)
            : _buildCategoryPage(context, category, subpage),
      ),
    );
  }

  Widget _buildOverview(
    BuildContext context,
    List<_SettingsCategory> categories,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final searching = _query.trim().isNotEmpty;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: '搜索设置',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: searching
                  ? IconButton(
                      tooltip: '清除搜索',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              isDense: true,
              filled: true,
              fillColor: scheme.surfaceContainerHighest,
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: scheme.primary, width: 1),
              ),
            ),
          ),
        ),
        Expanded(
          child: searching
              ? _buildSearchResults(context)
              : _buildOverviewList(context, categories),
        ),
      ],
    );
  }

  Widget _buildOverviewList(
    BuildContext context,
    List<_SettingsCategory> categories,
  ) {
    final children = <Widget>[];
    if (_recent.isNotEmpty) children.add(_buildRecentRow(context));
    var first = true;
    for (final group in _SettingsGroup.values) {
      final inGroup = categories
          .where((category) => category.group == group)
          .toList();
      if (inGroup.isEmpty) continue;
      children.add(SettingsGroupHeading(group.label, first: first));
      first = false;
      for (final category in inGroup) {
        children.add(
          SettingsNavTile(
            icon: category.icon,
            title: category.title,
            emphasized: true,
            onTap: () => _openCategory(category),
          ),
        );
      }
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: children,
    );
  }

  Widget _buildRecentRow(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '最近访问',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in _recent)
                ActionChip(
                  avatar: Icon(
                    Icons.history_rounded,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  label: Text(entry.label),
                  backgroundColor: colors.surfaceContainerHigh,
                  side: BorderSide.none,
                  onPressed: () => _openSearchEntry(entry),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = _query.trim().toLowerCase();
    final matches = _searchIndex
        .where(
          (entry) =>
              entry.label.toLowerCase().contains(query) ||
              entry.category.toLowerCase().contains(query) ||
              entry.keywords.toLowerCase().contains(query),
        )
        .toList();
    if (matches.isEmpty) {
      return const Center(child: Text('没有匹配的设置项'));
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        for (final entry in matches)
          ListTile(
            leading: Icon(Icons.search_rounded, color: colors.onSurfaceVariant),
            title: Text(entry.label),
            subtitle: Text(
              entry.subpage == null
                  ? entry.category
                  : '${entry.category} › ${entry.subpage}',
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.onSurfaceVariant,
            ),
            onTap: () => _openSearchEntry(entry),
          ),
      ],
    );
  }

  Widget _buildCategoryPage(
    BuildContext context,
    _SettingsCategory category,
    _SettingsSubpage? subpage,
  ) {
    if (subpage != null) {
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: subpage.builder(context, ref),
      );
    }
    final content = category.content;
    final subpages = category.subpages;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (content != null) ...content(context, ref),
        if (subpages.isNotEmpty) ...[
          SettingsGroupHeading(
            '更多设置',
            first: content == null,
          ),
          for (final subpage in subpages)
            SettingsNavTile(
              icon: subpage.icon,
              title: subpage.title,
              onTap: () => _openSubpage(category.title, subpage.title),
            ),
        ],
      ],
    );
  }
}

List<Widget> _playbackContent(BuildContext context, WidgetRef ref) {
  final autoOpenPlayer = ref.watch(autoOpenPlayerProvider);
  final volumeLeveling = ref.watch(volumeLevelingProvider);
  return [
    const SettingsGroupHeading('播放行为', first: true),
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
    const SettingsGroupHeading('音效'),
    SettingsNavTile(
      icon: Icons.equalizer_rounded,
      title: '均衡器与音效',
      subtitle: '均衡器预设、频段增益、响度增益与裕量',
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const EffectsPage()),
      ),
    ),
  ];
}

List<Widget> _qualityContent(BuildContext context, WidgetRef ref) {
  final quality = ref.watch(neteaseQualityProvider);
  final theme = Theme.of(context);
  return [
    const SettingsGroupHeading('在线播放音质', first: true),
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(
        '优先请求的音质；歌曲不支持时会自动降级。',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ),
    for (final option in NeteaseQuality.values)
      ListTile(
        title: Text(option.label),
        trailing: option == quality
            ? Icon(Icons.check_rounded, color: theme.colorScheme.primary)
            : null,
        onTap: () => ref.read(neteaseQualityProvider.notifier).setQuality(option),
      ),
  ];
}

String _formatLyricOffset(int milliseconds) => milliseconds == 0
    ? '0 ms'
    : '${milliseconds > 0 ? '+' : ''}$milliseconds ms';

List<Widget> _lyricContent(BuildContext context, WidgetRef ref) {
  final translation = ref.watch(showLyricTranslationProvider);
  final romanization = ref.watch(showLyricRomanizationProvider);
  final scale = ref.watch(lyricFontScaleProvider);
  final offset = ref.watch(lyricOffsetProvider);
  return [
    const SettingsGroupHeading('歌词内容', first: true),
    SwitchListTile(
      secondary: const Icon(Icons.translate_rounded),
      title: const Text('显示翻译'),
      subtitle: const Text('在歌词下方显示译文'),
      value: translation,
      onChanged: (value) =>
          ref.read(showLyricTranslationProvider.notifier).setEnabled(value),
    ),
    SwitchListTile(
      secondary: const Icon(Icons.record_voice_over_outlined),
      title: const Text('显示音译'),
      subtitle: const Text('为日语等歌曲显示罗马音'),
      value: romanization,
      onChanged: (value) =>
          ref.read(showLyricRomanizationProvider.notifier).setEnabled(value),
    ),
    const SettingsGroupHeading('字号与同步'),
    SettingsSliderRow(
      icon: Icons.music_note_rounded,
      title: '歌词字号',
      value: scale,
      min: LyricFontScaleController.minScale,
      max: LyricFontScaleController.maxScale,
      divisions: 12,
      label: '${(scale * 100).round()}%',
      subtitle: '调整播放页歌词文字的大小',
      onChanged: (value) =>
          ref.read(lyricFontScaleProvider.notifier).setScale(value),
    ),
    SettingsSliderRow(
      icon: Icons.timer_outlined,
      title: '歌词偏移',
      value: offset.toDouble(),
      min: LyricOffsetController.minMs.toDouble(),
      max: LyricOffsetController.maxMs.toDouble(),
      divisions: 40,
      label: _formatLyricOffset(offset),
      subtitle: '正值让歌词提前显示，负值让歌词延后',
      onChanged: (value) =>
          ref.read(lyricOffsetProvider.notifier).setOffsetMs(value.round()),
    ),
  ];
}

List<Widget> _displayContent(BuildContext context, WidgetRef ref) {
  final themeMode = ref.watch(themeModeProvider);
  final dynamicColor = ref.watch(dynamicColorProvider);
  final seed = ref.watch(themeSeedProvider);
  final theme = Theme.of(context);
  return [
    const SettingsGroupHeading('外观', first: true),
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
    const SettingsGroupHeading('主题色'),
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Text(
        dynamicColor ? '动态取色已开启，关闭后应用所选主题色。' : '选择应用主色调，默认品牌蓝（#0061A4）。',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in ThemeSeed.values)
            ChoiceChip(
              label: Text(option.label),
              avatar: CircleAvatar(backgroundColor: option.color, radius: 8),
              selected: option == seed,
              onSelected: (_) =>
                  ref.read(themeSeedProvider.notifier).setSeed(option),
            ),
        ],
      ),
    ),
  ];
}

List<Widget> _downloadContent(BuildContext context, WidgetRef ref) {
  final downloadDirectory = ref.watch(downloadDirectoryProvider);
  final downloadQuality = ref.watch(downloadQualityProvider);
  final cache = ref.watch(audioCacheStatusProvider);
  final cacheStatus = cache.value;
  final cacheUsedLabel = cacheStatus == null && cache.isLoading
      ? '计算中…'
      : Formatters.bytes(cacheStatus?.usedBytes ?? 0);
  final cacheLimitMb =
      cacheStatus?.limitMb ?? SettingsRepository.defaultAudioCacheLimitMb;

  return [
    const SettingsGroupHeading('下载', first: true),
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
    const SettingsGroupHeading('缓存'),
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
  ];
}

List<Widget> _privacyContent(BuildContext context, WidgetRef ref) {
  final recordSearchHistory = ref.watch(recordSearchHistoryProvider);
  final recordPlayHistory = ref.watch(recordPlayHistoryProvider);
  final neteaseSearchAccount = ref.watch(neteaseSearchAccountProvider);
  final neteasePlaybackAccount = ref.watch(neteasePlaybackAccountProvider);

  return [
    const SettingsGroupHeading('本地', first: true),
    SwitchListTile(
      secondary: const Icon(Icons.search_rounded),
      title: const Text('记录搜索历史'),
      subtitle: const Text('在搜索页保存输入过的关键词'),
      value: recordSearchHistory,
      onChanged: (value) =>
          ref.read(recordSearchHistoryProvider.notifier).setEnabled(value),
    ),
    SwitchListTile(
      secondary: const Icon(Icons.history_rounded),
      title: const Text('记录播放历史'),
      subtitle: const Text('在本机保存最近播放的曲目'),
      value: recordPlayHistory,
      onChanged: (value) =>
          ref.read(recordPlayHistoryProvider.notifier).setEnabled(value),
    ),
    const SettingsGroupHeading('网易云音乐'),
    SwitchListTile(
      secondary: const Icon(Icons.manage_search_rounded),
      title: const Text('搜索时携带账号信息'),
      subtitle: const Text('关闭后搜索请求以匿名身份发送'),
      value: neteaseSearchAccount,
      onChanged: (value) =>
          ref.read(neteaseSearchAccountProvider.notifier).setEnabled(value),
    ),
    SwitchListTile(
      secondary: const Icon(Icons.play_circle_outline_rounded),
      title: const Text('播放时携带账号信息'),
      subtitle: const Text('关闭后解析播放地址以匿名身份发送'),
      value: neteasePlaybackAccount,
      onChanged: (value) =>
          ref.read(neteasePlaybackAccountProvider.notifier).setEnabled(value),
    ),
  ];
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
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text('下载路径已更新')));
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
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text('缓存已清除')));
}
