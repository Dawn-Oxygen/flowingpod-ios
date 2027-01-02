import 'dart:convert';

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
    final sessions = await ref
        .read(neteaseRepositoryProvider)
        .fetchPrivateSessions(currentUserId: userId);
    return _applyLocalRead(sessions);
  }

  /// Zeroes the unread counter on sessions we already opened on this device,
  /// so the badge does not come back after every app restart.
  List<NeteasePrivateSession> _applyLocalRead(
    List<NeteasePrivateSession> sessions,
  ) {
    final store = ref.read(privateReadStoreProvider);
    return [
      for (final session in sessions)
        store.isRead(session)
            ? NeteasePrivateSession(
                user: session.user,
                lastMessage: session.lastMessage,
                lastTime: session.lastTime,
                unreadCount: 0,
              )
            : session,
    ];
  }

  Future<void> refresh() async {
    final userId = ref.read(neteaseAuthProvider).user?.userId ?? 0;
    state = await AsyncValue.guard(() async {
      final sessions = await ref
          .read(neteaseRepositoryProvider)
          .fetchPrivateSessions(currentUserId: userId);
      return _applyLocalRead(sessions);
    });
  }

  /// Locally clears the unread counter of one session once its chat is opened,
  /// and persists the read position so it survives app restarts.
  Future<void> markRead(int peerUserId, {int lastTime = 0}) async {
    final current = state.value;
    if (current == null) return;
    final session = current
        .where((s) => s.user.userId == peerUserId)
        .cast<NeteasePrivateSession?>()
        .firstWhere((s) => s != null, orElse: () => null);
    // Persist the read position with the conversation's latest timestamp.
    final time = lastTime > 0
        ? lastTime
        : (session?.lastTime ?? 0);
    if (time > 0) {
      await ref.read(privateReadStoreProvider).markRead(peerUserId, time);
    }
    if (session == null || session.unreadCount == 0) return;
    state = AsyncData([
      for (final s in current)
        if (s.user.userId == peerUserId)
          NeteasePrivateSession(
            user: s.user,
            lastMessage: s.lastMessage,
            lastTime: s.lastTime,
            unreadCount: 0,
          )
        else
          s,
    ]);
  }

  /// One-tap read-all: persist every session's latest timestamp as read.
  Future<void> markAllRead() async {
    final current = state.value;
    if (current == null || current.isEmpty) return;
    await ref.read(privateReadStoreProvider).markAllRead(current);
    state = AsyncData([
      for (final s in current)
        NeteasePrivateSession(
          user: s.user,
          lastMessage: s.lastMessage,
          lastTime: s.lastTime,
          unreadCount: 0,
        ),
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

/// Persistent per-session read state.
///
/// The NetEase web inbox only exposes a server-side `newMsgCount` snapshot,
/// which is recomputed on every `/msg/private/users` fetch and has no public
/// "mark read" route. To make "opening a conversation" stick across app
/// restarts we store, per peer, the timestamp up to which the conversation
/// has been read. Sessions whose last message is at or before that timestamp
/// are treated as read.
class PrivateReadStore {
  PrivateReadStore(this._prefs);

  static const String _key = 'private_msg_read_v1';

  final dynamic _prefs; // SharedPreferences; dynamic to avoid importing here.

  Map<String, int> _load() {
    final raw = _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in decoded.entries)
          entry.key: (entry.value as num).toInt(),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _save(Map<String, int> data) async {
    await _prefs.setString(_key, jsonEncode(data));
  }

  /// Latest read timestamp for [peerUserId] (0 = never opened).
  int readUpTo(int peerUserId) =>
      _load()['$peerUserId'] ?? 0;

  /// Marks the conversation with [peerUserId] as read up to [time].
  Future<void> markRead(int peerUserId, int time) async {
    final data = _load();
    final key = '$peerUserId';
    if (time <= (data[key] ?? 0)) return;
    data[key] = time;
    await _save(data);
  }

  /// Marks every currently-open conversation read (one-tap read-all).
  Future<void> markAllRead(Iterable<NeteasePrivateSession> sessions) async {
    final data = _load();
    for (final session in sessions) {
      final key = '${session.user.userId}';
      final t = session.lastTime;
      if (t > 0 && t > (data[key] ?? 0)) data[key] = t;
    }
    await _save(data);
  }

  /// Whether [session] still carries unread content locally.
  bool isRead(NeteasePrivateSession session) {
    final readAt = readUpTo(session.user.userId);
    return readAt > 0 && session.lastTime <= readAt;
  }
}

final Provider<PrivateReadStore> privateReadStoreProvider =
    Provider<PrivateReadStore>((ref) {
      return PrivateReadStore(ref.watch(sharedPreferencesProvider));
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
