import 'package:flowingpod/core/models/netease_notice.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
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
