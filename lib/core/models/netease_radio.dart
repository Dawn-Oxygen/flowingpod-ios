import 'json_utils.dart';
import 'media_track.dart';

/// One 播客分类 returned by `/djradio/category/get`.
class NeteaseRadioCategory {
  const NeteaseRadioCategory({
    required this.id,
    required this.name,
    this.picUrl = '',
  });

  final int id;
  final String name;
  final String picUrl;

  factory NeteaseRadioCategory.fromJson(Map<String, dynamic> json) =>
      NeteaseRadioCategory(
        id: JsonUtils.integer(json['id']),
        name: JsonUtils.string(json['name'], fallback: '分类'),
        picUrl: JsonUtils.string(json['picUrl'] ?? json['picURL']),
      );
}

/// A NetEase DJ radio (podcast channel).
class NeteaseRadio {
  const NeteaseRadio({
    required this.id,
    required this.name,
    this.coverUrl = '',
    this.description = '',
    this.programCount = 0,
    this.subCount = 0,
    this.djName = '',
    this.category = '',
    this.subscribed = false,
  });

  final int id;
  final String name;
  final String coverUrl;
  final String description;
  final int programCount;
  final int subCount;
  final String djName;
  final String category;
  final bool subscribed;

  factory NeteaseRadio.fromJson(Map<String, dynamic> json) {
    final dj = JsonUtils.map(json['dj']);
    return NeteaseRadio(
      id: JsonUtils.integer(json['id'] ?? json['radioId'] ?? json['rid']),
      name: JsonUtils.string(json['name'], fallback: '未命名电台'),
      coverUrl: JsonUtils.string(
        json['picUrl'] ??
            json['picURL'] ??
            json['intervenePicUrl'] ??
            json['coverUrl'],
      ),
      description: JsonUtils.string(json['desc'] ?? json['description']),
      programCount: JsonUtils.integer(json['programCount']),
      subCount: JsonUtils.integer(json['subCount']),
      djName: JsonUtils.string(json['djName'] ?? dj['nickname']),
      category: JsonUtils.string(json['category']),
      subscribed: JsonUtils.boolean(json['subed'] ?? json['subscribed']),
    );
  }
}

/// A single episode of a DJ radio.
class NeteaseDjProgram {
  const NeteaseDjProgram({
    required this.id,
    required this.name,
    this.coverUrl = '',
    this.duration = Duration.zero,
    this.playCount = 0,
    this.radioId = 0,
    this.radioName = '',
    this.createTime = 0,
    this.track,
  });

  final int id;
  final String name;
  final String coverUrl;
  final Duration duration;
  final int playCount;
  final int radioId;
  final String radioName;
  final int createTime;

  /// Playable song resolved from the episode's `mainSong`.
  final MediaTrack? track;

  factory NeteaseDjProgram.fromJson(Map<String, dynamic> json) {
    final mainSong = JsonUtils.map(json['mainSong']);
    final radio = JsonUtils.map(json['radio']);
    final album = JsonUtils.map(mainSong['al']).isNotEmpty
        ? JsonUtils.map(mainSong['al'])
        : JsonUtils.map(mainSong['album']);
    final artists = JsonUtils.list(mainSong['ar']).isNotEmpty
        ? JsonUtils.list(mainSong['ar'])
        : JsonUtils.list(mainSong['artists']);
    final durationMillis = JsonUtils.integer(mainSong['dt']);
    final legacyDuration = JsonUtils.integer(json['duration']);
    final songId = JsonUtils.integer(mainSong['id']);
    final name = JsonUtils.string(
      json['name'] ?? mainSong['name'],
      fallback: '未命名节目',
    );
    final coverUrl = JsonUtils.string(
      json['coverUrl'] ?? album['picUrl'] ?? mainSong['picUrl'],
    );
    final radioName = JsonUtils.string(
      json['radioName'] ?? radio['name'],
    );
    final artist = artists.isNotEmpty
        ? artists.map((item) => JsonUtils.string(item['name'])).join(' / ')
        : (radioName.isNotEmpty ? radioName : '播客');
    return NeteaseDjProgram(
      id: JsonUtils.integer(json['id'] ?? json['programId']),
      name: name,
      coverUrl: coverUrl,
      duration: durationMillis > 0
          ? Duration(milliseconds: durationMillis)
          : Duration(milliseconds: legacyDuration),
      playCount: JsonUtils.integer(json['playCount']),
      radioId: JsonUtils.integer(json['radioId'] ?? radio['id']),
      radioName: radioName,
      createTime: JsonUtils.integer(json['createTime']),
      track: songId > 0
          ? MediaTrack(
              songId: songId,
              title: name,
              artist: artist,
              cover: coverUrl,
              duration: durationMillis > 0
                  ? Duration(milliseconds: durationMillis)
                  : Duration(milliseconds: legacyDuration),
              artistId: artists.isEmpty
                  ? 0
                  : JsonUtils.integer(artists.first['id']),
              albumId: JsonUtils.integer(album['id']),
              albumName: JsonUtils.string(album['name']),
              vip: JsonUtils.integer(mainSong['fee']) == 1,
            )
          : null,
    );
  }
}
