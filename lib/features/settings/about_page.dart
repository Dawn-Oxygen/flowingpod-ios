import 'package:wmusic/core/models/update_check_frequency.dart';
import 'package:wmusic/features/settings/settings_widgets.dart';
import 'package:wmusic/state/providers.dart';
import 'package:wmusic/state/settings_reset.dart';
import 'package:wmusic/state/update_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// App information, update checking, the open source repository and the reset
/// action.
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  static const String developerName = 'Thirhythm';
  static const String developerUrl = 'https://github.com/Thirhythm';
  static const String repositoryUrl = 'https://github.com/Thirhythm/flowingpod';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(packageInfoProvider).version;
    final updateState = ref.watch(updateControllerProvider);
    final frequency = ref.watch(updateFrequencyProvider);
    final checking = updateState.status == UpdateCheckStatus.checking;

    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            leading: const Icon(Icons.info_outline_rounded),
            title: const Text('Wmusic'),
            subtitle: Text('版本 $version'),
          ),
          const SettingsGroupHeading('更新'),
          ListTile(
            leading: const Icon(Icons.system_update_rounded),
            title: const Text('检查更新'),
            subtitle: Text(_checkSubtitle(updateState, version)),
            trailing: checking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right_rounded),
            onTap: checking
                ? null
                : () => _checkForUpdate(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.sync_rounded),
            title: const Text('自动检查更新'),
            trailing: DropdownButtonHideUnderline(
              child: DropdownButton<UpdateCheckFrequency>(
                value: frequency,
                borderRadius: BorderRadius.circular(12),
                onChanged: (value) {
                  if (value != null) {
                    ref
                        .read(updateFrequencyProvider.notifier)
                        .setFrequency(value);
                  }
                },
                items: [
                  for (final option in UpdateCheckFrequency.values)
                    DropdownMenuItem<UpdateCheckFrequency>(
                      value: option,
                      child: Text(option.label),
                    ),
                ],
              ),
            ),
          ),
          const SettingsGroupHeading('关于'),
          _LinkTile(
            icon: Icons.person_outline_rounded,
            title: '开发者',
            subtitle: developerName,
            url: developerUrl,
          ),
          const ListTile(
            leading: Icon(Icons.gavel_outlined),
            title: Text('开源协议'),
            subtitle: Text('GPLv3'),
          ),
          _LinkTile(
            icon: Icons.code_rounded,
            title: '开源仓库',
            subtitle: repositoryUrl,
            url: repositoryUrl,
          ),
          const SettingsGroupHeading('重置'),
          ListTile(
            leading: const Icon(Icons.restart_alt_rounded),
            title: const Text('还原所有设置'),
            subtitle: const Text('保留登录状态与本地数据，重启后生效'),
            onTap: () => _confirmReset(context, ref),
          ),
        ],
      ),
    );
  }

  String _checkSubtitle(UpdateState state, String version) {
    switch (state.status) {
      case UpdateCheckStatus.checking:
        return '正在检查…';
      case UpdateCheckStatus.upToDate:
        return '已是最新版本';
      case UpdateCheckStatus.available:
        return '发现新版本 ${state.update?.version}';
      case UpdateCheckStatus.failed:
        return state.error ?? '检查更新失败';
      case UpdateCheckStatus.idle:
        return '检查应用是否有新版本';
    }
  }

  Future<void> _checkForUpdate(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(updateControllerProvider.notifier).checkNow();
    final result = ref.read(updateControllerProvider);
    switch (result.status) {
      case UpdateCheckStatus.upToDate:
        messenger.showSnackBar(const SnackBar(content: Text('已是最新版本')));
      case UpdateCheckStatus.failed:
        messenger.showSnackBar(
          SnackBar(content: Text(result.error ?? '检查更新失败')),
        );
      // A newer version is announced by the update prompt instead.
      case UpdateCheckStatus.available:
      case UpdateCheckStatus.checking:
      case UpdateCheckStatus.idle:
        break;
    }
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('还原所有设置'),
        content: const Text(
          '将界面、播放、音效、歌词等设置恢复为默认值。\n'
          '保留登录状态、账号与本地数据，不删除下载文件与缓存。\n\n'
          '还原后需重启应用，全部设置才会生效。确定还原吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('还原设置'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await resetAllSettings(ref);
    messenger.showSnackBar(
      const SnackBar(content: Text('所有设置已还原，登录状态已保留，请重启应用后使用')),
    );
  }
}

/// List row that hands its [url] to the system browser.
class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.url,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String url;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
    trailing: const Icon(Icons.open_in_new_rounded, size: 18),
    onTap: () => _open(context, url),
  );

  Future<void> _open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    var launched = false;
    try {
      launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } on Exception {
      launched = false;
    }
    if (!launched && context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text('无法打开链接：$url')));
    }
  }
}
