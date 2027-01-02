import 'package:flowingpod/core/models/json_utils.dart';

/// A NetEase MV entry returned by search, artist lists or MV detail.
class NeteaseMv {
  const NeteaseMv({
    required this.id,
    required this.name,
    this.artistId = 0,
    this.artistName = '',
    this.cover = '',
    this.duration = Duration.zero,
    this.playCount = 0,
    this.subCount = 0,
    this.publishTime = 0,
    this.briefDesc = '',
  });

  final int id;
  final String name;
  final int artistId;
  final String artistName;
  final String cover;
  final Duration duration;
  final int playCount;
  final int subCount;
  final int publishTime;
  final String briefDesc;

  factory NeteaseMv.fromJson(Map<String, dynamic> json) {
    final artists = JsonUtils.list(json['artists']).isNotEmpty
        ? JsonUtils.list(json['artists'])
        : JsonUtils.list(json['ar']);
    final durationMs = JsonUtils.integer(
      json['duration'] ?? json['dt'] ?? json['durationMs'],
    );
    return NeteaseMv(
      id: JsonUtils.integer(json['id'] ?? json['mvId'] ?? json['mvid']),
      name: JsonUtils.string(
        json['name'] ?? json['title'],
        fallback: '未知 MV',
      ),
      artistId: artists.isEmpty
          ? JsonUtils.integer(json['artistId'])
          : JsonUtils.integer(artists.first['id']),
      artistName: artists.isNotEmpty
          ? artists
                .map((artist) => JsonUtils.string(artist['name']))
                .where((name) => name.isNotEmpty)
                .join(' / ')
          : JsonUtils.string(
              json['artistName'] ?? json['artist'],
              fallback: '未知歌手',
            ),
      cover: JsonUtils.string(
        json['cover'] ?? json['picUrl'] ?? json['imgurl'] ?? json['coverUrl'],
      ),
      duration: durationMs > 0
          ? Duration(milliseconds: durationMs)
          : Duration.zero,
      playCount: JsonUtils.integer(json['playCount'] ?? json['playTime']),
      subCount: JsonUtils.integer(json['subCount'] ?? json['subedCount']),
      publishTime: JsonUtils.integer(
        json['publishTime'] ?? json['pubTime'] ?? json['releaseTime'],
      ),
      briefDesc: JsonUtils.string(json['briefDesc'] ?? json['desc']),
    );
  }
}
