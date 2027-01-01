import 'json_utils.dart';

/// A single NetEase song entry.
///
/// The model is serialisable so the current queue can be restored after the
/// app restarts.
class MediaTrack {
  const MediaTrack({
    required this.title,
    required this.artist,
    required this.cover,
    this.songId = 0,
    this.artistId = 0,
    this.albumId = 0,
    this.albumName = '',
    this.duration = Duration.zero,
    this.playCount = 0,
    this.vip = false,
    this.localFilePath,
  });

  final String title;
  final String artist;
  final String cover;
  final int songId;
  final int artistId;

  /// NetEase album id; zero when the entry does not carry album metadata.
  final int albumId;
  final String albumName;
  final Duration duration;
  final int playCount;

  /// NetEase VIP-only song (`fee == 1`).
  final bool vip;

  /// Absolute path when this entry points at an on-device audio file; local
  /// entries play directly from disk even when they have no NetEase `songId`.
  final String? localFilePath;

  /// A stable identity for a queue entry.
  String get id => localFilePath != null
      ? 'local:$localFilePath'
      : 'netease:$songId';

  /// `true` once the entry carries a playable NetEase song id.
  bool get isResolved => songId > 0;

  /// Whether the entry can be stored in a playlist.
  bool get canFavorite => songId > 0;

  String get displayTitle => title;

  factory MediaTrack.fromJson(Map<String, dynamic> json) => MediaTrack(
    title: JsonUtils.string(json['title']),
    artist: JsonUtils.string(json['artist']),
    cover: JsonUtils.string(json['cover']),
    songId: JsonUtils.integer(json['songId']),
    artistId: JsonUtils.integer(json['artistId']),
    albumId: JsonUtils.integer(json['albumId']),
    albumName: JsonUtils.string(json['albumName']),
    duration: Duration(milliseconds: JsonUtils.integer(json['durationMs'])),
    playCount: JsonUtils.integer(json['playCount']),
    vip: json['vip'] == true,
    localFilePath: json['localFilePath'] is String
        ? json['localFilePath'] as String
        : null,
  );

  Map<String, dynamic> toJson() => {
    'title': title,
    'artist': artist,
    'cover': cover,
    'songId': songId,
    'artistId': artistId,
    'albumId': albumId,
    'albumName': albumName,
    'durationMs': duration.inMilliseconds,
    'playCount': playCount,
    'vip': vip,
    if (localFilePath != null) 'localFilePath': localFilePath,
  };

  MediaTrack copyWith({
    String? title,
    String? artist,
    String? cover,
    int? songId,
    int? artistId,
    int? albumId,
    String? albumName,
    Duration? duration,
    int? playCount,
    bool? vip,
    String? localFilePath,
  }) => MediaTrack(
    title: title ?? this.title,
    artist: artist ?? this.artist,
    cover: cover ?? this.cover,
    songId: songId ?? this.songId,
    artistId: artistId ?? this.artistId,
    albumId: albumId ?? this.albumId,
    albumName: albumName ?? this.albumName,
    duration: duration ?? this.duration,
    playCount: playCount ?? this.playCount,
    vip: vip ?? this.vip,
    localFilePath: localFilePath ?? this.localFilePath,
  );

  @override
  bool operator ==(Object other) => other is MediaTrack && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'MediaTrack($id, $title)';
}
