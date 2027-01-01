import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/api/netease_account_store.dart';
import 'package:flowingpod/features/login/netease_login_page.dart';
import 'package:flowingpod/state/account_controller.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/user_avatar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Saved accounts: switch between them, remove one, or sign in another.
class AccountsPage extends ConsumerWidget {
  const AccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(savedAccountsProvider);
    final currentId = ref.watch(
      neteaseAuthProvider.select((state) => state.user?.userId),
    );
    return PlayerScaffold(
      title: const Text('账号管理'),
      actions: [
        IconButton(
          tooltip: '登录其他账号',
          icon: const Icon(Icons.add_rounded),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const NeteaseLoginPage()),
          ),
        ),
      ],
      body: accountsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('账号加载失败：$error')),
        data: (accounts) => ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            if (accounts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  '还没有保存的账号。登录后会自动记住当前账号，方便以后一键切换。',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final account in accounts)
              _AccountTile(
                account: account,
                isCurrent: account.userId == currentId,
              ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NeteaseLoginPage(),
                  ),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('登录其他账号'),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                '最多保存 5 个账号，登录凭据通过系统安全存储加密保存在本机。',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountTile extends ConsumerWidget {
  const _AccountTile({required this.account, required this.isCurrent});

  final NeteaseSavedAccount account;
  final bool isCurrent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: UserAvatar(url: account.avatarUrl, size: 44),
      title: Text(
        account.nickname,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(isCurrent ? '当前登录' : '网易云账号 ${account.userId}'),
      onTap: isCurrent ? null : () => _switch(context, ref),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isCurrent)
            Icon(Icons.check_circle_rounded, color: scheme.primary)
          else
            TextButton(
              onPressed: () => _switch(context, ref),
              child: const Text('切换'),
            ),
          IconButton(
            tooltip: '删除已保存账号',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _forget(context, ref),
          ),
        ],
      ),
    );
  }

  Future<void> _switch(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(savedAccountsProvider.notifier).switchTo(account);
      messenger.showSnackBar(
        SnackBar(content: Text('已切换到 ${account.nickname}')),
      );
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _forget(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(savedAccountsProvider.notifier).forget(account.userId);
    messenger.showSnackBar(SnackBar(content: Text('已删除 ${account.nickname}')));
  }
}
