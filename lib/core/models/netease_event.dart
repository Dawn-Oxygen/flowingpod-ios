import 'dart:convert';

import 'package:flowingpod/core/models/json_utils.dart';
import 'package:flowingpod/core/models/media_track.dart';

/// 动态配图：图片登记接口（`/api/upload/event/img/v1`）返回的图片信息。
class NeteaseEventPicture {
  const NeteaseEventPicture({
    required this.originId,
    required this.squareId,
    required this.rectangleId,
    this.pcSquareId = '',
    this.pcRectangleId = '',
    this.originJpgId = '',
    this.format = 'jpg',
    this.width = 0,
    this.height = 0,
  });

  final String originId;
  final String squareId;
  final String rectangleId;
  final String pcSquareId;
  final String pcRectangleId;
  final String originJpgId;
  final String format;
  final int width;
  final int height;

  /// 发布动态 `pics` 参数需要的字段（与官方客户端一致）。
  Map<String, dynamic> toPicsJson() => {
    'originId': originId,
    'squareId': squareId,
    'rectangleId': rectangleId,
    if (pcSquareId.isNotEmpty) 'pcSquareId': pcSquareId,
    if (pcRectangleId.isNotEmpty) 'pcRectangleId': pcRectangleId,
    if (originJpgId.isNotEmpty) 'originJpgId': originJpgId,
    'format': format,
    if (width > 0) 'width': width,
    if (height > 0) 'height': height,
  };

  factory NeteaseEventPicture.fromJson(
    Map<String, dynamic> json, {
    String fallbackFormat = 'jpg',
  }) {
    String idOf(String field, String strField) {
      final direct = JsonUtils.string(json[field]);
      if (direct.isNotEmpty && direct != 'null') return direct;
      final str = JsonUtils.string(json[strField]);
      return str == 'null' ? '' : str;
    }

    return NeteaseEventPicture(
      originId: idOf('originId', 'originIdStr'),
      squareId: idOf('squareId', 'squareIdStr'),
      rectangleId: idOf('rectangleId', 'rectangleIdStr'),
      pcSquareId: idOf('pcSquareId', 'pcSquareIdStr'),
      pcRectangleId: idOf('pcRectangleId', 'pcRectangleIdStr'),
      originJpgId: idOf('originJpgId', 'originJpgIdStr'),
      format: JsonUtils.string(
        json['format'],
        fallback: fallbackFormat,
      ),
      width: JsonUtils.integer(json['width']),
      height: JsonUtils.integer(json['height']),
    );
  }
}

/// A NetEase moments (动态) entry: a shared song, a forwarded post or a text
/// update in the friends feed.
class NeteaseEvent {
  const NeteaseEvent({
    required this.id,
    required this.type,
    required this.userId,
    required this.nickname,
    this.avatarUrl = '',
    this.text = '',
    this.time = 0,
    this.threadId = '',
    this.likedCount = 0,
    this.commentCount = 0,
    this.shareCount = 0,
    this.liked = false,
    this.song,
    this.pictures = const [],
    this.forward,
  });

  final int id;

  /// NetEase activity type: 18 share song, 22 forward, 17 text, ...
  final int type;
  final int userId;
  final String nickname;
  final String avatarUrl;
  final String text;

  /// Publish time in milliseconds since epoch.
  final int time;

  /// Comment thread id (`A_EV_2_...`); comments and likes target this.
  final String threadId;
  final int likedCount;
  final int commentCount;
  final int shareCount;
  final bool liked;
  final MediaTrack? song;
  final List<String> pictures;

  /// Original post of a forwarded event.
  final NeteaseEvent? forward;

  String get effectiveThreadId {
    if (threadId.isNotEmpty) return threadId;
    // Event threads are keyed by both the event and its author.
    return userId > 0 ? 'A_EV_2_${id}_$userId' : 'A_EV_2_$id';
  }

  factory NeteaseEvent.fromJson(
    Map<String, dynamic> json, {
    bool includeForward = true,
  }) {
    final info = JsonUtils.map(json['info']);
    final user = JsonUtils.map(
      json['user'] ?? json['sender'] ?? info['user'],
    );
    final id = JsonUtils.integer(
      json['id'] ?? json['eventId'] ?? info['eventId'],
    );
    final type = JsonUtils.integer(
      json['type'] ?? json['eventType'] ?? info['eventType'],
    );
    final decoded = _decodeJsonField(json['json']);
    var time = JsonUtils.integer(
      json['showTime'] ??
          json['eventTime'] ??
          json['createTime'] ??
          json['time'] ??
          info['time'],
    );
    if (time > 0 && time < 100000000000) time *= 1000;

    final pictures = <String>{
      ..._pictures(json['pics']),
      ..._pictures(decoded['pics']),
    }.toList();

    final commentThread = JsonUtils.map(info['commentThread']);
    String firstNonEmpty(List<Object?> values) {
      for (final value in values) {
        final text = JsonUtils.string(value);
        if (text.isNotEmpty) return text;
      }
      return '';
    }

    final threadId = firstNonEmpty([
      json['threadId'],
      info['threadId'],
      info['commentThreadId'],
      commentThread['id'],
      decoded['threadId'],
      decoded['commentThreadId'],
    ]);

    final songJson = JsonUtils.map(decoded['song']);
    final song = songJson.isEmpty ? null : _trackFromJson(songJson);

    NeteaseEvent? forward;
    if (includeForward) {
      final rawForward = json['forward'] ?? decoded['event'] ?? json['event'];
      if (rawForward != null) {
        final forwardJson = rawForward is String
            ? _decodeJsonField(rawForward)
            : JsonUtils.map(rawForward);
        if (forwardJson.isNotEmpty) {
          forward = NeteaseEvent.fromJson(forwardJson, includeForward: false);
        }
      }
    }

    final text = JsonUtils.string(
      decoded['msg'] ??
          decoded['text'] ??
          json['msg'] ??
          json['text'] ??
          info['msg'],
    ).trim();

    return NeteaseEvent(
      id: id,
      type: type,
      userId: JsonUtils.integer(user['userId'] ?? json['userId']),
      nickname: JsonUtils.string(
        user['nickname'] ?? json['nickname'],
        fallback: '网易云用户',
      ),
      avatarUrl: JsonUtils.string(user['avatarUrl'] ?? json['avatarUrl']),
      text: text,
      time: time,
      threadId: threadId,
      likedCount: JsonUtils.integer(
        info['likedCount'] ?? json['likedCount'],
      ),
      commentCount: JsonUtils.integer(
        info['commentCount'] ?? json['commentCount'],
      ),
      shareCount: JsonUtils.integer(
        info['shareCount'] ?? json['shareCount'],
      ),
      liked: JsonUtils.boolean(info['liked'] ?? json['liked']),
      song: song,
      pictures: pictures,
      forward: forward,
    );
  }

  NeteaseEvent copyWith({
    bool? liked,
    int? likedCount,
    int? commentCount,
    int? shareCount,
  }) => NeteaseEvent(
    id: id,
    type: type,
    userId: userId,
    nickname: nickname,
    avatarUrl: avatarUrl,
    text: text,
    time: time,
    threadId: threadId,
    likedCount: likedCount ?? this.likedCount,
    commentCount: commentCount ?? this.commentCount,
    shareCount: shareCount ?? this.shareCount,
    liked: liked ?? this.liked,
    song: song,
    pictures: pictures,
    forward: forward,
  );

  /// `json` is a JSON-encoded string in the API; accept a map as well.
  static Map<String, dynamic> _decodeJsonField(Object? value) {
    if (value is Map) return JsonUtils.map(value);
    if (value is String && value.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map) return JsonUtils.map(decoded);
      } on FormatException {
        // Malformed payloads simply yield no extra content.
      }
    }
    return const {};
  }

  static List<String> _pictures(Object? raw) {
    if (raw is! List) return const [];
    final urls = <String>[];
    for (final item in raw) {
      if (item is String && item.isNotEmpty) {
        urls.add(item);
        continue;
      }
      if (item is Map) {
        final url = JsonUtils.string(
          item['originUrl'] ?? item['url'] ?? item['picUrl'] ?? item['imageUrl'],
        );
        if (url.isNotEmpty) urls.add(url);
      }
    }
    return urls;
  }

  static MediaTrack? _trackFromJson(Map<String, dynamic> song) {
    final id = JsonUtils.integer(song['id']);
    if (id <= 0) return null;
    final artists = JsonUtils.list(song['ar']).isNotEmpty
        ? JsonUtils.list(song['ar'])
        : JsonUtils.list(song['artists']);
    final album = JsonUtils.map(song['al']).isNotEmpty
        ? JsonUtils.map(song['al'])
        : JsonUtils.map(song['album']);
    final durationMs = JsonUtils.integer(song['dt'] ?? song['duration']);
    return MediaTrack(
      songId: id,
      title: JsonUtils.string(song['name'], fallback: '未知歌曲'),
      artist: artists.isEmpty
          ? JsonUtils.string(song['artist'], fallback: '未知歌手')
          : artists
                .map((artist) => JsonUtils.string(artist['name']))
                .where((name) => name.isNotEmpty)
                .join(' / '),
      cover: JsonUtils.string(album['picUrl'] ?? song['picUrl']),
      duration: durationMs > 0
          ? Duration(milliseconds: durationMs)
          : Duration.zero,
      artistId: artists.isEmpty ? 0 : JsonUtils.integer(artists.first['id']),
      albumId: JsonUtils.integer(album['id']),
      albumName: JsonUtils.string(album['name']),
      vip: JsonUtils.integer(song['fee']) == 1,
    );
  }
}
