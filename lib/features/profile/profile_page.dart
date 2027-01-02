import 'package:flowingpod/features/login/accounts_page.dart';
import 'package:flowingpod/features/messages/notifications_page.dart';
import 'package:flowingpod/features/messages/private_messages_page.dart';
import 'package:flowingpod/features/moments/moments_page.dart';
import 'package:flowingpod/features/profile/cloud_music_page.dart';
import 'package:flowingpod/features/profile/listen_together_page.dart';
import 'package:flowingpod/features/profile/subscribed_albums_page.dart';
import 'package:flowingpod/features/profile/user_assets_pages.dart';
import 'package:flowingpod/features/profile/user_social_pages.dart';
import 'package:flowingpod/features/settings/settings_page.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/notification_controller.dart';
import 'package:flowingpod/state/private_message_controller.dart';
import 'package:flowingpod/widgets/netease_account_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Account overview and the entry point into the settings.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(
      neteaseAuthProvider.select((state) => state.user?.userId),
    );
    final unreadNotices = ref.watch(unreadNoticesProvider);
    final unreadPrivate = ref.watch(privateUnreadCountProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const NeteaseAccountCard(),
          if (userId != null) ...[
            _UserStatsStrip(userId: userId),
            ListTile(
              leading: const Icon(Icons.bar_chart_rounded),
              title: const Text('听歌排行'),
              subtitle: const Text('最近一周与所有时间播放记录'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => UserRecordPage(userId: userId),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.people_outline_rounded),
              title: const Text('收藏的歌手'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SubscribedArtistsPage(),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.album_outlined),
              title: const Text('收藏的专辑'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SubscribedAlbumsPage(),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.notifications_none),
              title: const Text('消息通知'),
              subtitle: const Text('评论、回复、点赞与 @ 提醒'),
              trailing: _UnreadBadge(count: unreadNotices),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const NotificationsPage(),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.mail_outline_rounded),
              title: const Text('私信'),
              subtitle: const Text('与网易云好友文字聊天、分享歌曲'),
              trailing: _UnreadBadge(count: unreadPrivate),
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PrivateMessagesPage(),
                  ),
                );
                if (!context.mounted) return;
                await ref.read(privateSessionsProvider.notifier).refresh();
              },
            ),
            ListTile(
              leading: const Icon(Icons.cloud_outlined),
              title: const Text('我的云盘'),
              subtitle: const Text('网易云盘音乐在线播放'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const CloudMusicPage()),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.forum_outlined),
              title: const Text('我的动态'),
              subtitle: const Text('我发布的歌曲分享与转发'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MomentsPage(userId: userId, title: '我的动态'),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: const Text('一起听'),
              subtitle: const Text('创建或加入房间，与好友同步听歌'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ListenTogetherPage(),
                ),
              ),
            ),
          ],
          ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: const Text('账号管理'),
            subtitle: const Text('密码 / Cookie 登录与多账号切换'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AccountsPage()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('设置'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
    );
  }
}

/// 未读数红点；为 0 时不占位。
class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Badge(label: Text(count > 99 ? '99+' : '$count'));
  }
}

class _UserStatsStrip extends ConsumerWidget {
  const _UserStatsStrip({required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(userDetailProvider(userId));
    return detail.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (data) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FollowListPage(
                    userId: userId,
                    followers: false,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('关注 ${data.follows}'),
              ),
            ),
            const SizedBox(width: 16),
            InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FollowListPage(
                    userId: userId,
                    followers: true,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('粉丝 ${data.followeds}'),
              ),
            ),
            const SizedBox(width: 16),
            InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MomentsPage(userId: userId, title: '我的动态'),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('动态 ${data.eventCount}'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
