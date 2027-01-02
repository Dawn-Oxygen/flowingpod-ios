import 'package:flowingpod/core/models/netease_notice.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/private_message_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Notifications (comment / reply / like) for the signed-in account.
final AsyncNotifierProvider<NotificationsController, List<NeteaseNotice>>
notificationsProvider =
    AsyncNotifierProvider<NotificationsController, List<NeteaseNotice>>(
      NotificationsController.new,
    );

class NotificationsController extends AsyncNotifier<List<NeteaseNotice>> {
  @override
  Future<List<NeteaseNotice>> build() async {
    final loggedIn = ref.watch(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
    );
    if (!loggedIn) return const [];
    return ref.read(neteaseRepositoryProvider).fetchNotices();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      if (!ref.read(neteaseAuthProvider).isLoggedIn) {
        return const <NeteaseNotice>[];
      }
      return ref.read(neteaseRepositoryProvider).fetchNotices();
    });
  }
}

/// Timestamp (ms) up to which notifications and mentions count as read.
final NotifierProvider<NoticeSeenController, int> noticesSeenAtProvider =
    NotifierProvider<NoticeSeenController, int>(NoticeSeenController.new);

class NoticeSeenController extends Notifier<int> {
  static const prefsKey = 'netease_notices_seen_at_ms_v1';

  @override
  int build() => ref.watch(sharedPreferencesProvider).getInt(prefsKey) ?? 0;

  /// Advances the read marker to the newest of [times] and persists it.
  Future<void> markSeen(Iterable<int> times) async {
    var latest = state;
    for (final time in times) {
      if (time > latest) latest = time;
    }
    if (latest <= state) return;
    state = latest;
    await ref.read(sharedPreferencesProvider).setInt(prefsKey, latest);
  }
}

/// Unread count of 消息通知 + @我, for entry badges.
final Provider<int> unreadNoticesProvider = Provider<int>((ref) {
  final seenAt = ref.watch(noticesSeenAtProvider);
  var count = 0;
  for (final notice
      in ref.watch(notificationsProvider).value ?? const <NeteaseNotice>[]) {
    if (notice.time > seenAt) count++;
  }
  for (final mention
      in ref.watch(mentionsProvider).value ?? const <NeteaseNotice>[]) {
    if (mention.time > seenAt) count++;
  }
  return count;
});

/// Unread notifications plus unread private messages, for tab badges.
final Provider<int> totalUnreadProvider = Provider<int>(
  (ref) =>
      ref.watch(unreadNoticesProvider) + ref.watch(privateUnreadCountProvider),
);

/// Mentions (`@我`) for the signed-in account.
final AsyncNotifierProvider<MentionsController, List<NeteaseNotice>>
mentionsProvider =
    AsyncNotifierProvider<MentionsController, List<NeteaseNotice>>(
      MentionsController.new,
    );

class MentionsController extends AsyncNotifier<List<NeteaseNotice>> {
  @override
  Future<List<NeteaseNotice>> build() async {
    final loggedIn = ref.watch(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
    );
    if (!loggedIn) return const [];
    return ref.read(neteaseRepositoryProvider).fetchMentions();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      if (!ref.read(neteaseAuthProvider).isLoggedIn) {
        return const <NeteaseNotice>[];
      }
      return ref.read(neteaseRepositoryProvider).fetchMentions();
    });
  }
}
