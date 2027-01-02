import 'package:flowingpod/core/models/json_utils.dart';
import 'package:flowingpod/core/models/media_track.dart';

/// A NetEase artist summary as shown in search results or artist cards.
class NeteaseArtistCard {
  const NeteaseArtistCard({
    required this.id,
    required this.name,
    this.picUrl = '',
    this.albumSize = 0,
    this.musicSize = 0,
  });

  final int id;
  final String name;
  final String picUrl;
  final int albumSize;
  final int musicSize;

  factory NeteaseArtistCard.fromJson(Map<String, dynamic> json) =>
      NeteaseArtistCard(
        id: JsonUtils.integer(json['id']),
        name: JsonUtils.string(json['name'], fallback: '未知歌手'),
        picUrl: JsonUtils.string(json['picUrl'] ?? json['img1v1Url']),
        albumSize: JsonUtils.integer(json['albumSize']),
        musicSize: JsonUtils.integer(json['musicSize']),
      );
}

/// A NetEase album summary.
class NeteaseAlbumCard {
  const NeteaseAlbumCard({
    required this.id,
    required this.name,
    this.artistName = '',
    this.artistId = 0,
    this.picUrl = '',
    this.size = 0,
    this.publishTime = 0,
  });

  final int id;
  final String name;
  final String artistName;
  final int artistId;
  final String picUrl;
  final int size;
  final int publishTime;

  factory NeteaseAlbumCard.fromJson(Map<String, dynamic> json) {
    final artist = JsonUtils.map(json['artist']);
    return NeteaseAlbumCard(
      id: JsonUtils.integer(json['id']),
      name: JsonUtils.string(json['name'], fallback: '未知专辑'),
      artistName: JsonUtils.string(artist['name'], fallback: '未知歌手'),
      artistId: JsonUtils.integer(artist['id']),
      picUrl: JsonUtils.string(json['picUrl']),
      size: JsonUtils.integer(json['size']),
      publishTime: JsonUtils.integer(json['publishTime']),
    );
  }
}

/// Full detail of an artist: profile plus the hottest songs.
class NeteaseArtistDetail {
  const NeteaseArtistDetail({
    required this.artist,
    required this.hotSongs,
  });

  final NeteaseArtistCard artist;
  final List<MediaTrack> hotSongs;
}

/// Album metadata together with its tracks.
class NeteaseAlbumDetail {
  const NeteaseAlbumDetail({required this.album, required this.tracks});

  final NeteaseAlbumCard album;
  final List<MediaTrack> tracks;
}

/// Resource kinds supported by the comment endpoints, with NetEase thread
/// prefixes (`R_SO_4_` songs, `A_PL_0_` playlists).
enum CommentResourceType {
  song('R_SO_4_'),
  playlist('A_PL_0_'),
  mv('R_MV_5_'),
  event('A_EV_2_');

  const CommentResourceType(this.threadPrefix);

  final String threadPrefix;
}

/// One comment on a song or a playlist.
class NeteaseComment {
  const NeteaseComment({
    required this.commentId,
    required this.content,
    this.userId = 0,
    this.createdAt = 0,
    this.likedCount = 0,
    this.liked = false,
    this.nickname = '',
    this.avatarUrl = '',
    this.images = const [],
    this.replyCount = 0,
  });

  final int commentId;
  final String content;
  final int userId;
  final int createdAt;
  final int likedCount;
  final bool liked;
  final String nickname;
  final String avatarUrl;
  final List<String> images;
  final int replyCount;

  factory NeteaseComment.fromJson(Map<String, dynamic> json) {
    final user = JsonUtils.map(json['user']);
    final pics = <String>[];
    for (final pic in JsonUtils.list(json['pics'])) {
      final url = JsonUtils.string(
        JsonUtils.map(pic)['originUrl'] ?? JsonUtils.map(pic)['url'],
      );
      if (url.isNotEmpty) pics.add(url);
    }
    final singlePic = JsonUtils.string(json['imageUrl']);
    if (pics.isEmpty && singlePic.isNotEmpty) pics.add(singlePic);
    return NeteaseComment(
      commentId: JsonUtils.integer(json['commentId']),
      content: JsonUtils.string(json['content']),
      userId: JsonUtils.integer(user['userId'] ?? json['userId']),
      createdAt: JsonUtils.integer(json['time']),
      likedCount: JsonUtils.integer(json['likedCount']),
      liked: JsonUtils.boolean(json['liked']),
      nickname: JsonUtils.string(user['nickname'], fallback: '匿名用户'),
      avatarUrl: JsonUtils.string(user['avatarUrl']),
      images: pics,
      replyCount: JsonUtils.integer(json['replyCount']),
    );
  }

  NeteaseComment copyWith({
    int? likedCount,
    bool? liked,
    List<String>? images,
    int? replyCount,
  }) => NeteaseComment(
    commentId: commentId,
    content: content,
    userId: userId,
    createdAt: createdAt,
    likedCount: likedCount ?? this.likedCount,
    liked: liked ?? this.liked,
    nickname: nickname,
    avatarUrl: avatarUrl,
    images: images ?? this.images,
    replyCount: replyCount ?? this.replyCount,
  );
}

/// One page of replies inside a comment floor.
class NeteaseCommentFloor {
  const NeteaseCommentFloor({
    required this.comments,
    required this.hasMore,
    required this.cursor,
  });

  final List<NeteaseComment> comments;
  final bool hasMore;
  final int cursor;
}

/// One entry of the NetEase hot-search ranking.
class NeteaseHotSearchItem {
  const NeteaseHotSearchItem({
    required this.keyword,
    this.score = 0,
    this.iconUrl = '',
  });

  final String keyword;
  final int score;
  final String iconUrl;

  factory NeteaseHotSearchItem.fromJson(Map<String, dynamic> json) =>
      NeteaseHotSearchItem(
        keyword: JsonUtils.string(
          json['searchWord'] ?? json['word'] ?? json['keyword'],
        ).trim(),
        score: JsonUtils.integer(json['score']),
        iconUrl: JsonUtils.string(json['iconUrl'] ?? json['imgUrl']),
      );
}

/// 歌词搜索结果：歌曲信息与命中的歌词片段。
class NeteaseLyricSearchItem {
  const NeteaseLyricSearchItem({required this.track, this.lyric = ''});

  final MediaTrack track;

  /// 去掉高亮标签后的歌词片段。
  final String lyric;

  /// 去掉接口返回的 `<em>` 等高亮标签并还原常见 HTML 实体。
  static String plainSnippet(String raw) => raw
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&apos;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .trim();
}

/// Public profile summary of a NetEase user (`/v1/user/detail/{uid}`).
class NeteaseUserDetail {
  const NeteaseUserDetail({
    required this.userId,
    required this.nickname,
    this.avatarUrl = '',
    this.signature = '',
    this.follows = 0,
    this.followeds = 0,
    this.eventCount = 0,
    this.followed = false,
  });

  final int userId;
  final String nickname;
  final String avatarUrl;
  final String signature;

  /// Number of accounts this user follows (`follows` in the API).
  final int follows;

  /// Number of followers (`followeds` in the API).
  final int followeds;
  final int eventCount;
  final bool followed;

  factory NeteaseUserDetail.fromJson(Map<String, dynamic> json) {
    // Real responses wrap the profile in `data.profile`; older fixtures and
    // some routes put it at the top level.
    final data = JsonUtils.map(json['data']);
    final root = data.isNotEmpty ? data : json;
    final profile = JsonUtils.map(root['profile']).isNotEmpty
        ? JsonUtils.map(root['profile'])
        : JsonUtils.map(json['profile']);
    final source = profile.isNotEmpty ? profile : root;
    return NeteaseUserDetail(
      userId: JsonUtils.integer(
        source['userId'] ?? root['userId'] ?? json['userId'],
      ),
      nickname: JsonUtils.string(source['nickname'], fallback: '网易云用户'),
      avatarUrl: JsonUtils.string(source['avatarUrl']),
      signature: JsonUtils.string(source['signature']),
      follows: JsonUtils.integer(source['follows'] ?? root['follows']),
      followeds: JsonUtils.integer(source['followeds'] ?? root['followeds']),
      eventCount: JsonUtils.integer(source['eventCount'] ?? root['eventCount']),
      followed: JsonUtils.boolean(
        source['followed'] ?? root['followed'] ?? json['followed'],
      ),
    );
  }
}
