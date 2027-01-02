import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_message.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Inbox sessions of the signed-in NetEase account.
final AsyncNotifierProvider<
  PrivateSessionsController,
  List<NeteasePrivateSession>
>
privateSessionsProvider =
    AsyncNotifierProvider<
      PrivateSessionsController,
      List<NeteasePrivateSession>
    >(PrivateSessionsController.new);

class PrivateSessionsController
    extends AsyncNotifier<List<NeteasePrivateSession>> {
  @override
  Future<List<NeteasePrivateSession>> build() async {
    final userId = ref.watch(
      neteaseAuthProvider.select((state) => state.user?.userId),
    );
    if (userId == null) return const [];
    return ref
        .read(neteaseRepositoryProvider)
        .fetchPrivateSessions(currentUserId: userId);
  }

  Future<void> refresh() async {
    final userId = ref.read(neteaseAuthProvider).user?.userId ?? 0;
    state = await AsyncValue.guard(
      () => ref
          .read(neteaseRepositoryProvider)
          .fetchPrivateSessions(currentUserId: userId),
    );
  }

  /// Locally clears the unread counter of one session once its chat is opened.
  void markRead(int peerUserId) {
    final current = state.value;
    if (current == null) return;
    if (!current.any(
      (session) => session.user.userId == peerUserId && session.unreadCount > 0,
    )) {
      return;
    }
    state = AsyncData([
      for (final session in current)
        if (session.user.userId == peerUserId)
          NeteasePrivateSession(
            user: session.user,
            lastMessage: session.lastMessage,
            lastTime: session.lastTime,
            unreadCount: 0,
          )
        else
          session,
    ]);
  }
}

/// Total unread private messages across inbox sessions.
final Provider<int> privateUnreadCountProvider = Provider<int>((ref) {
  final sessions =
      ref.watch(privateSessionsProvider).value ??
      const <NeteasePrivateSession>[];
  return sessions.fold<int>(0, (sum, session) => sum + session.unreadCount);
});

final privateChatProvider =
    AsyncNotifierProvider.family<
      PrivateChatController,
      List<NeteasePrivateMessage>,
      int
    >((peerUserId) => PrivateChatController(peerUserId));

class PrivateChatController extends AsyncNotifier<List<NeteasePrivateMessage>> {
  PrivateChatController(this.peerUserId);

  final int peerUserId;

  bool _polling = false;

  int get _myUserId =>
      ref.read(neteaseAuthProvider).user?.userId ?? 0;

  @override
  Future<List<NeteasePrivateMessage>> build() async {
    ref.watch(neteaseAuthProvider.select((state) => state.user?.userId));
    return ref
        .read(neteaseRepositoryProvider)
        .fetchPrivateHistory(userId: peerUserId);
  }

  Future<void> refresh() async {
    if (!ref.mounted) return;
    state = await AsyncValue.guard(
      () => ref
          .read(neteaseRepositoryProvider)
          .fetchPrivateHistory(userId: peerUserId),
    );
  }

  /// Loads an older page using the earliest message timestamp as `before`.
  Future<int> loadOlder() async {
    final current = state.value;
    if (current == null || current.isEmpty) return 0;
    final before = current.first.time;
    final older = await ref
        .read(neteaseRepositoryProvider)
        .fetchPrivateHistory(userId: peerUserId, before: before);
    if (!ref.mounted || older.isEmpty) return 0;
    final seen = {for (final m in current) m.id};
    final fresh = [
      for (final m in older)
        if (!seen.contains(m.id)) m,
    ];
    fresh.sort((a, b) => a.time.compareTo(b.time));
    state = AsyncData([...fresh, ...current]);
    return fresh.length;
  }

  /// Fetches the newest page and merges it only when something changed.
  /// Scheduled by the chat page's `Timer.periodic` so it stops on pop.
  Future<void> pollLatest() async {
    if (!ref.mounted || _polling || !state.hasValue) return;
    _polling = true;
    try {
      final latest = await ref
          .read(neteaseRepositoryProvider)
          .fetchPrivateHistory(userId: peerUserId, limit: 30);
      if (!ref.mounted || latest.isEmpty || !state.hasValue) return;
      final current = state.value ?? const <NeteasePrivateMessage>[];
      final currentIds = {for (final m in current) m.id};
      final hasNew = latest.any((m) => !currentIds.contains(m.id));
      if (!hasNew) return;
      final merged = <String, NeteasePrivateMessage>{
        for (final m in current) m.id: m,
        for (final m in latest) m.id: m,
      }.values.toList()..sort((a, b) => a.time.compareTo(b.time));
      state = AsyncData(merged);
    } catch (_) {
      // Polling failures are silent; the next tick retries.
    } finally {
      _polling = false;
    }
  }

  Future<void> sendText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final tempId = 'local_${DateTime.now().millisecondsSinceEpoch}';
    final optimistic = NeteasePrivateMessage(
      id: tempId,
      senderId: _myUserId,
      receiverId: peerUserId,
      time: DateTime.now().millisecondsSinceEpoch,
      text: trimmed,
    );
    _appendOptimistic(optimistic);
    try {
      final sent = await ref
          .read(neteaseRepositoryProvider)
          .sendPrivateText(targetUserId: peerUserId, text: trimmed);
      _replaceOptimistic(tempId, optimistic.copyWith(id: sent.id));
    } catch (_) {
      _removeMessage(tempId);
      rethrow;
    }
  }

  Future<void> sendSong(MediaTrack track) async {
    if (track.songId <= 0) {
      throw StateError('本地或未识别的歌曲无法通过网易云私信分享');
    }
    final tempId = 'local_song_${DateTime.now().millisecondsSinceEpoch}';
    final card = NeteaseMessageSong(
      songId: track.songId,
      name: track.title,
      artist: track.artist,
      cover: track.cover,
    );
    final optimistic = NeteasePrivateMessage(
      id: tempId,
      senderId: _myUserId,
      receiverId: peerUserId,
      time: DateTime.now().millisecondsSinceEpoch,
      text: '',
      song: card,
      rawType: 'song',
    );
    _appendOptimistic(optimistic);
    try {
      final sent = await ref
          .read(neteaseRepositoryProvider)
          .sendPrivateSong(
            targetUserId: peerUserId,
            songId: track.songId,
          );
      _replaceOptimistic(tempId, optimistic.copyWith(id: sent.id));
    } catch (_) {
      _removeMessage(tempId);
      rethrow;
    }
  }

  void _appendOptimistic(NeteasePrivateMessage message) {
    if (!ref.mounted) return;
    final current = state.value ?? const <NeteasePrivateMessage>[];
    state = AsyncData([...current, message]);
  }

  void _replaceOptimistic(String tempId, NeteasePrivateMessage next) {
    if (!ref.mounted) return;
    final current = state.value ?? const <NeteasePrivateMessage>[];
    state = AsyncData([
      for (final m in current) if (m.id == tempId) next else m,
    ]);
  }

  void _removeMessage(String id) {
    if (!ref.mounted) return;
    final current = state.value ?? const <NeteasePrivateMessage>[];
    state = AsyncData([
      for (final m in current)
        if (m.id != id) m,
    ]);
  }
}
