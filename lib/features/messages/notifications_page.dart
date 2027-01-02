import 'package:flowingpod/core/models/netease_notice.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/features/login/netease_login_page.dart';
import 'package:flowingpod/features/messages/private_messages_page.dart';
import 'package:flowingpod/features/profile/user_social_pages.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/notification_controller.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/user_avatar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 消息中心：通知、@我 与 私信。
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
    );
    if (!loggedIn) {
      return PlayerScaffold(
        title: const Text('消息'),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('请先登录网易云账号查看消息通知'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NeteaseLoginPage(),
                  ),
                ),
                child: const Text('去登录'),
              ),
            ],
          ),
        ),
      );
    }
    final unreadTimes = [
      for (final notice
          in ref.watch(notificationsProvider).value ??
              const <NeteaseNotice>[])
        if (notice.time > 0) notice.time,
      for (final mention
          in ref.watch(mentionsProvider).value ?? const <NeteaseNotice>[])
        if (mention.time > 0) mention.time,
    ];
    if (unreadTimes.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        ref.read(noticesSeenAtProvider.notifier).markSeen(unreadTimes);
      });
    }
    return DefaultTabController(
      length: 3,
      child: PlayerScaffold(
        title: const Text('消息'),
        bottom: const TabBar(
          tabs: [
            Tab(text: '通知'),
            Tab(text: '@我'),
            Tab(text: '私信'),
          ],
        ),
        body: const TabBarView(
          children: [_NoticesTab(), _MentionsTab(), PrivateMessagesView()],
        ),
      ),
    );
  }
}

class _NoticesTab extends ConsumerWidget {
  const _NoticesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) => _NoticeList(
    value: ref.watch(notificationsProvider),
    emptyText: '暂无新通知',
    onRefresh: () => ref.read(notificationsProvider.notifier).refresh(),
  );
}

class _MentionsTab extends ConsumerWidget {
  const _MentionsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) => _NoticeList(
    value: ref.watch(mentionsProvider),
    emptyText: '还没有人 @ 你',
    onRefresh: () => ref.read(mentionsProvider.notifier).refresh(),
  );
}

class _NoticeList extends StatelessWidget {
  const _NoticeList({
    required this.value,
    required this.emptyText,
    required this.onRefresh,
  });

  final AsyncValue<List<NeteaseNotice>> value;
  final String emptyText;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return value.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('消息加载失败：$error', textAlign: TextAlign.center),
            ),
            TextButton(onPressed: onRefresh, child: const Text('重试')),
          ],
        ),
      ),
      data: (notices) => RefreshIndicator(
        onRefresh: onRefresh,
        child: notices.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(child: Text(emptyText)),
                  ),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: notices.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, indent: 72),
                itemBuilder: (context, index) =>
                    _NoticeTile(notice: notices[index]),
              ),
      ),
    );
  }
}

class _NoticeTile extends StatelessWidget {
  const _NoticeTile({required this.notice});

  final NeteaseNotice notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = notice.time > 0
        ? Formatters.relativeTime(
            DateTime.fromMillisecondsSinceEpoch(notice.time),
          )
        : '';
    return ListTile(
      leading: UserAvatar(url: notice.senderAvatar, size: 44),
      title: Text(
        '${notice.senderName} ${notice.actionLabel}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        notice.summary,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: time.isEmpty
          ? null
          : Text(time, style: theme.textTheme.labelSmall),
      onTap: notice.senderId > 0
          ? () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => UserProfilePage(userId: notice.senderId),
              ),
            )
          : null,
    );
  }
}
