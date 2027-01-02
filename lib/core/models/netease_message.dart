import 'dart:convert';

import 'package:flowingpod/core/models/json_utils.dart';
import 'package:flowingpod/core/models/netease_user.dart';

/// A song card embedded inside a private-message payload.
class NeteaseMessageSong {
  const NeteaseMessageSong({
    required this.songId,
    required this.name,
    this.artist = '',
    this.cover = '',
  });

  final int songId;
  final String name;
  final String artist;
  final String cover;

  factory NeteaseMessageSong.fromJson(Map<String, dynamic> json) {
    final ar = JsonUtils.list(json['ar']).isNotEmpty
        ? JsonUtils.list(json['ar'])
        : JsonUtils.list(json['artists']);
    final al = JsonUtils.map(json['al']).isNotEmpty
        ? JsonUtils.map(json['al'])
        : JsonUtils.map(json['album']);
    return NeteaseMessageSong(
      songId: JsonUtils.integer(json['id'] ?? json['songId']),
      name: JsonUtils.string(json['name'], fallback: '未知歌曲'),
      artist: ar.isEmpty
          ? JsonUtils.string(json['artistName'])
          : ar.map((item) => JsonUtils.string(item['name'])).join(' / '),
      cover: JsonUtils.string(al['picUrl'] ?? json['picUrl'] ?? json['coverUrl']),
    );
  }
}

/// One private chat message.
class NeteasePrivateMessage {
  const NeteasePrivateMessage({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.time,
    required this.text,
    this.song,
    this.rawType = 'text',
  });

  final String id;
  final int senderId;
  final int receiverId;
  final int time;
  final String text;
  final NeteaseMessageSong? song;
  final String rawType;

  NeteasePrivateMessage copyWith({
    String? id,
    int? senderId,
    int? receiverId,
    int? time,
    String? text,
    NeteaseMessageSong? song,
  }) => NeteasePrivateMessage(
    id: id ?? this.id,
    senderId: senderId ?? this.senderId,
    receiverId: receiverId ?? this.receiverId,
    time: time ?? this.time,
    text: text ?? this.text,
    song: song ?? this.song,
    rawType: rawType,
  );

  bool isMine(int myUserId) => senderId == myUserId;

  String get summary {
    if (song != null) {
      return text.isEmpty ? '[歌曲] ${song!.name}' : '${song!.name} · $text';
    }
    return text;
  }

  factory NeteasePrivateMessage.fromJson(Map<String, dynamic> json) {
    // Real history rows keep the payload JSON in `msg`; older fixtures use
    // `content`. Accept both, as a JSON string, a map or plain text.
    Object? rawContent = json['msg'];
    if (rawContent == null ||
        (rawContent is String && rawContent.trim().isEmpty)) {
      rawContent = json['content'];
    }
    Map<String, dynamic> contentMap = const {};
    var fallbackText = '';
    if (rawContent is Map) {
      contentMap = rawContent.map((key, value) => MapEntry('$key', value));
    } else if (rawContent is String) {
      try {
        final decoded = jsonDecode(rawContent);
        if (decoded is Map) {
          contentMap = decoded.map((key, value) => MapEntry('$key', value));
        } else {
          fallbackText = rawContent;
        }
      } on FormatException {
        fallbackText = rawContent;
      }
    }

    final generalMsg = JsonUtils.map(contentMap['generalMsg']);
    NeteaseMessageSong? song;
    final songJson = contentMap['song'] is Map
        ? JsonUtils.map(contentMap['song'])
        : (contentMap['songs'] is List &&
              JsonUtils.list(contentMap['songs']).isNotEmpty
          ? JsonUtils.map(JsonUtils.list(contentMap['songs']).first)
          : (contentMap['songInfo'] is Map
                ? JsonUtils.map(contentMap['songInfo'])
                : const <String, dynamic>{}));
    final songId = JsonUtils.integer(
      songJson['id'] ??
          contentMap['songId'] ??
          (json['type'] == 'song' ? json['id'] : null),
    );
    if (songJson.isNotEmpty || songId > 0) {
      song = NeteaseMessageSong.fromJson(
        songJson.isEmpty ? {'id': songId} : songJson,
      );
    } else if (generalMsg.isNotEmpty && JsonUtils.integer(generalMsg['resId']) > 0) {
      final generalId = JsonUtils.integer(generalMsg['resId']);
      song = NeteaseMessageSong(
        songId: generalId,
        name: JsonUtils.string(
          generalMsg['title'] ?? generalMsg['resName'],
          fallback: '未知歌曲',
        ),
        artist: JsonUtils.string(generalMsg['subTitle']),
        cover: JsonUtils.string(generalMsg['cover']),
      );
    }

    final typeRaw = json['type'] ?? contentMap['type'] ?? 'text';
    final text = JsonUtils.string(
      contentMap['msg'] ??
          contentMap['text'] ??
          contentMap['pushMsg'] ??
          generalMsg['inboxBriefContent'],
      fallback: fallbackText,
    ).trim();

    final fromUser = JsonUtils.map(json['fromUser']);
    final toUser = JsonUtils.map(json['toUser']);
    var senderId = JsonUtils.integer(
      fromUser['userId'] ?? json['fromUserId'],
    );
    if (senderId <= 0) senderId = JsonUtils.integer(json['userId']);

    return NeteasePrivateMessage(
      id: JsonUtils.string(json['msgId'] ?? json['id'], fallback: '${json['time']}'),
      senderId: senderId,
      receiverId: JsonUtils.integer(toUser['userId'] ?? json['toUserId']),
      time: JsonUtils.integer(json['time'] ?? json['sendTime']),
      text: text,
      song: song,
      rawType: '$typeRaw',
    );
  }
}

/// One row of the private-message inbox (peer profile + last message preview).
class NeteasePrivateSession {
  const NeteasePrivateSession({
    required this.user,
    this.lastMessage,
    this.lastTime = 0,
    this.unreadCount = 0,
  });

  final NeteaseUser user;
  final NeteasePrivateMessage? lastMessage;
  final int lastTime;
  final int unreadCount;

  /// Parses `/api/msg/private/users` defensively across response layouts:
  /// the real inbox carries one `msgs[]` entry per conversation with both
  /// `fromUser` / `toUser` profiles and a `lastMsg` payload; older layouts
  /// pair a `privateUser` array with flat `msgs` entries.
  ///
  /// [currentUserId] is the signed-in account so the peer is always the other
  /// side of the conversation; without it the sender of the last message is
  /// assumed to be the peer.
  static List<NeteasePrivateSession> listFromResponse(
    Map<String, dynamic> json, {
    int currentUserId = 0,
  }) {
    final body = JsonUtils.map(json['data']).isNotEmpty
        ? JsonUtils.map(json['data'])
        : json;
    final rawUsers = JsonUtils.list(
      body['privateUser'] ?? body['users'] ?? body['list'],
    );
    final rawMsgs = JsonUtils.list(body['msgs'] ?? body['messages']);

    if (rawUsers.isNotEmpty) {
      return _legacySessions(rawUsers, rawMsgs);
    }

    final sessions = <NeteasePrivateSession>[];
    final seen = <int>{};
    for (final map in rawMsgs) {
      final summary = JsonUtils.map(map['user']);
      final fromUser = JsonUtils.map(map['fromUser']);
      final toUser = JsonUtils.map(map['toUser']);
      final fromId = JsonUtils.integer(
        fromUser['userId'] ?? summary['fromUserId'],
      );
      final toId = JsonUtils.integer(
        toUser['userId'] ?? summary['toUserId'],
      );

      // `user.id` is the conversation key, not a user id; prefer the profile
      // on the other side of the signed-in account.
      final peerIsTo = currentUserId > 0 && fromId == currentUserId;
      final peerProfile = peerIsTo ? toUser : fromUser;
      var peerId = JsonUtils.integer(peerProfile['userId']);
      if (peerId <= 0) peerId = peerIsTo ? toId : fromId;
      if (peerId <= 0 || peerId == currentUserId || !seen.add(peerId)) {
        continue;
      }

      final lastTime = JsonUtils.integer(
        map['lastMsgTime'] ?? summary['lastMsgTime'],
      );
      NeteasePrivateMessage? lastMessage;
      final lastRaw = map['lastMsg'] ?? map['lastMessage'];
      if (lastRaw != null) {
        lastMessage = NeteasePrivateMessage.fromJson({
          'id': map['lastMsgId'],
          'fromUser': fromUser,
          'toUser': toUser,
          'time': lastTime,
          'msg': lastRaw,
        });
      }

      sessions.add(
        NeteasePrivateSession(
          user: NeteaseUser(
            userId: peerId,
            nickname: JsonUtils.string(
              peerProfile['nickname'],
              fallback: '网易云用户',
            ),
            avatarUrl: JsonUtils.string(peerProfile['avatarUrl']),
            signature: JsonUtils.string(peerProfile['signature']),
          ),
          lastMessage: lastMessage,
          lastTime: lastTime > 0 ? lastTime : (lastMessage?.time ?? 0),
          unreadCount: JsonUtils.integer(
            map['newMsgCount'] ??
                summary['newMsgCount'] ??
                map['unreadCount'],
          ),
        ),
      );
    }

    sessions.sort((a, b) => b.lastTime.compareTo(a.lastTime));
    return sessions;
  }

  static List<NeteasePrivateSession> _legacySessions(
    List<Map<String, dynamic>> rawUsers,
    List<Map<String, dynamic>> rawMsgs,
  ) {
    final msgByUser = <int, NeteasePrivateMessage>{};
    for (final raw in rawMsgs) {
      final msg = NeteasePrivateMessage.fromJson(raw);
      final peerId = JsonUtils.integer(raw['userId']);
      final key = peerId > 0
          ? peerId
          : (msg.senderId > 0 ? msg.senderId : msg.receiverId);
      if (key <= 0) continue;
      final existing = msgByUser[key];
      if (existing == null || msg.time >= existing.time) {
        msgByUser[key] = msg;
      }
    }

    final sessions = <NeteasePrivateSession>[];
    final seen = <int>{};
    for (final raw in rawUsers) {
      final map = JsonUtils.map(raw);
      final nestedUser = JsonUtils.map(map['user']);
      final profile = nestedUser.isNotEmpty ? nestedUser : map;
      final userId = JsonUtils.integer(profile['userId'] ?? profile['id']);
      if (userId <= 0 || !seen.add(userId)) continue;
      final last = msgByUser[userId];
      final unreadRaw = map['unreadCount'] ?? map['unread'];
      sessions.add(
        NeteasePrivateSession(
          user: NeteaseUser(
            userId: userId,
            nickname: JsonUtils.string(profile['nickname'], fallback: '网易云用户'),
            avatarUrl: JsonUtils.string(profile['avatarUrl']),
            signature: JsonUtils.string(profile['signature']),
          ),
          lastMessage: last,
          lastTime: last?.time ?? JsonUtils.integer(map['lastTime']),
          unreadCount: JsonUtils.integer(unreadRaw),
        ),
      );
    }

    // Fallback when only `msgs` came back without a `privateUser` array.
    if (sessions.isEmpty) {
      for (final entry in msgByUser.entries) {
        final raw = rawMsgs.firstWhere((item) {
          final m = NeteasePrivateMessage.fromJson(item);
          return entry.key == JsonUtils.integer(item['userId']) ||
              entry.key == m.senderId;
        }, orElse: () => const {});
        final peerId = entry.key;
        final rawMap = JsonUtils.map(raw);
        final fromUser = JsonUtils.map(rawMap['fromUser']);
        final toUser = JsonUtils.map(rawMap['toUser']);
        final peerProfile = (JsonUtils.integer(toUser['userId']) == peerId &&
                toUser.isNotEmpty)
            ? toUser
            : fromUser;
        sessions.add(
          NeteasePrivateSession(
            user: NeteaseUser(
              userId: peerId,
              nickname: JsonUtils.string(
                peerProfile['nickname'],
                fallback: '用户 $peerId',
              ),
              avatarUrl: JsonUtils.string(peerProfile['avatarUrl']),
            ),
            lastMessage: entry.value,
            lastTime: entry.value.time,
            unreadCount: JsonUtils.integer(rawMap['unreadCount']),
          ),
        );
      }
    }

    sessions.sort((a, b) => b.lastTime.compareTo(a.lastTime));
    return sessions;
  }
}
