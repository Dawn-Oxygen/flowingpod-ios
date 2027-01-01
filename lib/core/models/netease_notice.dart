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
    final user = JsonUtils.map(json['user']);
    final event = JsonUtils.map(json['event']);
    final eventUser = JsonUtils.map(event['user']);
    final sender = user.isNotEmpty ? user : eventUser;
    final comment = JsonUtils.map(json['comment']);
    final content = JsonUtils.string(
      comment['content'] ??
          json['content'] ??
          json['msg'] ??
          json['message'] ??
          json['forwards'] ??
          event['content'] ??
          event['forwards'],
    );
    return NeteaseNotice(
      id: JsonUtils.integer(json['msgid'] ?? json['id'] ?? json['msgId']),
      kind: _kindOf(json['type']),
      senderId: JsonUtils.integer(
        sender['userId'] ?? json['userId'] ?? json['uid'],
      ),
      senderName: JsonUtils.string(
        sender['nickname'] ?? json['nickname'],
        fallback: '网易云用户',
      ),
      senderAvatar: JsonUtils.string(sender['avatarUrl'] ?? json['avatarUrl']),
      content: content,
      resourceTitle: JsonUtils.string(
        json['resourceTitle'] ?? json['title'],
      ),
      resourceId: JsonUtils.integer(json['resourceId'] ?? comment['resourceId']),
      time: JsonUtils.integer(json['time'] ?? json['noticeTime']),
    );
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
