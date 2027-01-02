import 'json_utils.dart';

/// A NetEase Cloud Music playlist belonging to (or collected by) the account.
class NeteasePlaylist {
  const NeteasePlaylist({
    required this.id,
    required this.name,
    this.userId = 0,
    this.coverUrl = '',
    this.trackCount = 0,
    this.playCount = 0,
    this.specialType = 0,
    this.subscribed = false,
  });

  final int id;
  final String name;
  final int userId;
  final String coverUrl;
  final int trackCount;

  /// 播放量，歌单广场卡片展示用；列表接口未返回时为 0。
  final int playCount;

  /// `5` marks the account's 我喜欢的音乐 playlist.
  final int specialType;

  /// `true` when the playlist belongs to someone else and was collected.
  final bool subscribed;

  bool get isLiked => specialType == 5;

  factory NeteasePlaylist.fromJson(Map<String, dynamic> json) =>
      NeteasePlaylist(
        id: JsonUtils.integer(json['id']),
        name: JsonUtils.string(json['name'], fallback: '未命名歌单'),
        userId: JsonUtils.integer(json['userId']),
        coverUrl: JsonUtils.string(json['coverImgUrl'] ?? json['picUrl']),
        trackCount: JsonUtils.integer(json['trackCount']),
        playCount: JsonUtils.integer(json['playCount']),
        specialType: JsonUtils.integer(json['specialType']),
        subscribed: JsonUtils.boolean(json['subscribed']),
      );
}

/// 歌单广场的一个分类（语种 / 风格 / 场景 / 情感 / 主题）。
class NeteasePlaylistCategory {
  const NeteasePlaylistCategory({
    required this.name,
    this.category = 0,
    this.hot = false,
  });

  final String name;

  /// 0 语种 / 1 风格 / 2 场景 / 3 情感 / 4 主题。
  final int category;

  /// 是否为热门分类。
  final bool hot;

  /// 分类所属分组名，用于歌单广场的两级筛选。
  String get groupLabel => labelOfGroup(category);

  static String labelOfGroup(int category) => switch (category) {
    0 => '语种',
    1 => '风格',
    2 => '场景',
    3 => '情感',
    4 => '主题',
    _ => '其他',
  };

  factory NeteasePlaylistCategory.fromJson(Map<String, dynamic> json) =>
      NeteasePlaylistCategory(
        name: JsonUtils.string(json['name']).trim(),
        category: JsonUtils.integer(json['category']),
        hot: JsonUtils.boolean(json['hot']),
      );
}
