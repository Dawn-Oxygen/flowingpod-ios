import 'package:flowingpod/core/models/netease_message.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/features/messages/chat_page.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/private_message_controller.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 私信会话列表页。
class PrivateMessagesPage extends StatelessWidget {
  const PrivateMessagesPage({super.key});

  @override
  Widget build(BuildContext context) => const PlayerScaffold(
    title: Text('私信'),
    body: PrivateMessagesView(),
  );
}

/// 私信会话列表内容，可独立嵌入消息中心的分页中。
class PrivateMessagesView extends ConsumerWidget {
  const PrivateMessagesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
    );
    if (!loggedIn) {
      return const Center(child: Text('请先登录网易云账号查看私信'));
    }
    return ref
        .watch(privateSessionsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => _ErrorRetry(
            message: '$error',
            onRetry: () =>
                ref.read(privateSessionsProvider.notifier).refresh(),
          ),
          data: (sessions) => Column(
            children: [
              if (sessions.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    icon: const Icon(Icons.done_all_rounded, size: 18),
                    label: const Text('一键已读'),
                    onPressed: () => ref
                        .read(privateSessionsProvider.notifier)
                        .markAllRead(),
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () =>
                      ref.read(privateSessionsProvider.notifier).refresh(),
                  child: sessions.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(child: Text('还没有私信会话')),
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: sessions.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1, indent: 80),
                          itemBuilder: (context, index) {
                            final session = sessions[index];
                            return _SessionTile(
                              session: session,
                              onTap: () {
                                ref
                                    .read(privateSessionsProvider.notifier)
                                    .markRead(
                                      session.user.userId,
                                      lastTime: session.lastTime,
                                    );
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ChatPage(
                                      peerUserId: session.user.userId,
                                      peerName: session.user.nickname,
                                      peerAvatar: session.user.avatarUrl,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session, required this.onTap});

  final NeteasePrivateSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final time = session.lastTime > 0
        ? Formatters.relativeTime(
            DateTime.fromMillisecondsSinceEpoch(session.lastTime),
          )
        : '';
    return ListTile(
      leading: CoverImage(
        url: session.user.avatarUrl,
        size: 48,
        radius: 24,
      ),
      title: Text(
        session.user.nickname,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        session.lastMessage?.summary ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            time,
            style: Theme.of(context).textTheme.labelSmall,
          ),
          if (session.unreadCount > 0) ...[
            const SizedBox(height: 4),
            Badge(label: Text('${session.unreadCount}')),
          ],
        ],
      ),
      onTap: onTap,
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}
