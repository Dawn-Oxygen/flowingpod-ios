import 'dart:convert';

import 'json_utils.dart';

/// Category of a message centre entry.
enum NeteaseNoticeKind { comment, reply, like, at, other }

/// One row in 消息通知 (comments, replies, likes) or @我 (mentions).
class NeteaseNotice {
  const NeteaseNotice({
    required this.id,
    required this.kind,
    this.senderId = 0,
    this.senderName = '网易云用户',
    this.senderAvatar = '',
    this.content = '',
    this.resourceTitle = '',
    this.resourceId = 0,
    this.time = 0,
  });

  final int id;
  final NeteaseNoticeKind kind;
  final int senderId;
  final String senderName;
  final String senderAvatar;
  final String content;
  final String resourceTitle;
  final int resourceId;
  final int time;

  String get actionLabel => switch (kind) {
    NeteaseNoticeKind.comment => '评论了你',
    NeteaseNoticeKind.reply => '回复了你',
    NeteaseNoticeKind.like => '赞了你的评论',
    NeteaseNoticeKind.at => '提到了你',
    NeteaseNoticeKind.other => '给你发来一条消息',
  };

  /// Single-line preview shown below the action label.
  String get summary {
    final text = content.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return resourceTitle.isEmpty ? actionLabel : resourceTitle;
    return text;
  }

  factory NeteaseNotice.fromJson(Map<String, dynamic> json) {
    // Real `/msg/notices` rows keep the payload JSON in `notice`; the top-level
    // `userId` is the recipient (self), never the sender. Flat fixtures and
    // `/forwards/get` rows carry the fields directly on the item.
    final decoded = _decodeNotice(json['notice']);
    final payload = decoded.isNotEmpty ? decoded : json;
    final user = JsonUtils.map(payload['user'] ?? json['user']);
    final event = JsonUtils.map(payload['event'] ?? json['event']);
    final track = JsonUtils.map(payload['track'] ?? json['track']);
    final eventUser = JsonUtils.map(event['user']);
    final trackUser = JsonUtils.map(track['user']);
    final sender = user.isNotEmpty
        ? user
        : eventUser.isNotEmpty
        ? eventUser
        : trackUser;
    final comment = JsonUtils.map(payload['comment'] ?? json['comment']);
    final trackJson = _decodeNotice(track['json']);
    final content = JsonUtils.string(
      comment['content'] ??
          json['content'] ??
          json['msg'] ??
          json['message'] ??
          json['forwards'] ??
          event['content'] ??
          event['forwards'] ??
          trackJson['msg'] ??
          trackJson['text'],
    );
    final kind = decoded.isNotEmpty
        ? _kindOfPayload(payload['type'], comment: comment, track: track)
        : _kindOf(json['type']);
    final senderId = JsonUtils.integer(
      sender['userId'] ??
          (decoded.isEmpty ? (json['userId'] ?? json['uid']) : null),
    );
    return NeteaseNotice(
      id: JsonUtils.integer(json['msgid'] ?? json['id'] ?? json['msgId']),
      kind: kind,
      senderId: senderId,
      senderName: JsonUtils.string(
        sender['nickname'] ?? json['nickname'],
        fallback: '网易云用户',
      ),
      senderAvatar: JsonUtils.string(sender['avatarUrl'] ?? json['avatarUrl']),
      content: content,
      resourceTitle: JsonUtils.string(
        json['resourceTitle'] ?? json['title'] ?? trackJson['title'],
      ),
      resourceId: JsonUtils.integer(
        json['resourceId'] ??
            comment['resourceId'] ??
            track['id'] ??
            event['id'],
      ),
      time: JsonUtils.integer(
        json['time'] ?? json['noticeTime'] ?? comment['time'],
      ),
    );
  }

  /// Decodes the `notice` (or embedded event `json`) payload; accepts a map
  /// or a JSON string and yields an empty map when absent.
  static Map<String, dynamic> _decodeNotice(Object? raw) {
    if (raw is Map) return JsonUtils.map(raw);
    if (raw is String && raw.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return JsonUtils.map(decoded);
      } on FormatException {
        // Malformed payloads simply yield no extra content.
      }
    }
    return const {};
  }

  /// Maps the numeric types used by the real `notice` payload.
  ///
  /// `6` is a comment / reply on the account's comment, `1` is a friend's new
  /// event (carrying a `track`).
  static NeteaseNoticeKind _kindOfPayload(
    Object? raw, {
    required Map<String, dynamic> comment,
    required Map<String, dynamic> track,
  }) {
    if (raw is num) {
      switch (raw.toInt()) {
        case 6:
          return NeteaseNoticeKind.reply;
        case 1:
          return NeteaseNoticeKind.other;
        case 2:
          return NeteaseNoticeKind.reply;
        case 3:
          return NeteaseNoticeKind.like;
        case 4:
          return NeteaseNoticeKind.at;
      }
    }
    if (comment.isNotEmpty) return NeteaseNoticeKind.reply;
    if (track.isNotEmpty) return NeteaseNoticeKind.other;
    return _kindOf(raw);
  }

  static NeteaseNoticeKind _kindOf(Object? raw) {
    if (raw is num) {
      return switch (raw.toInt()) {
        1 => NeteaseNoticeKind.comment,
        2 => NeteaseNoticeKind.reply,
        3 => NeteaseNoticeKind.like,
        4 => NeteaseNoticeKind.at,
        _ => NeteaseNoticeKind.other,
      };
    }
    final text = '${raw ?? ''}'.toLowerCase();
    if (text.contains('reply') || text.contains('回复')) {
      return NeteaseNoticeKind.reply;
    }
    if (text.contains('like') || text.contains('赞')) {
      return NeteaseNoticeKind.like;
    }
    if (text.contains('at') || text.contains('@') || text.contains('提到')) {
      return NeteaseNoticeKind.at;
    }
    if (text.contains('comment') || text.contains('评论')) {
      return NeteaseNoticeKind.comment;
    }
    return NeteaseNoticeKind.other;
  }
}
