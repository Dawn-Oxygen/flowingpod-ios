import 'dart:convert';

import 'package:flowingpod/core/models/media_track.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On-device index of downloaded NetEase tracks.
///
/// The downloaded files themselves are named after the song, so this index
/// keeps the metadata (song id, cover, artist, duration) needed to list and
/// play them again after a restart.
class LocalDownloadsRepository {
  LocalDownloadsRepository(this._prefs);

  static const String _key = 'downloaded_netease_tracks_v1';

  final SharedPreferences _prefs;

  List<MediaTrack> load() {
    final raw = _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final tracks = <MediaTrack>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final track = MediaTrack.fromJson(
          item.map((key, value) => MapEntry('$key', value)),
        );
        if (track.songId > 0) tracks.add(track);
      }
      return tracks;
    } on FormatException {
      return const [];
    }
  }

  Future<void> record(MediaTrack track) async {
    if (track.songId <= 0) return;
    final current = load();
    final next = [
      for (final item in current)
        if (item.songId != track.songId) item,
      track.copyWith(localFilePath: null),
    ];
    await _save(next);
  }

  Future<void> remove(int songId) async {
    if (songId <= 0) return;
    final next = [
      for (final item in load())
        if (item.songId != songId) item,
    ];
    await _save(next);
  }

  Future<void> _save(List<MediaTrack> tracks) => _prefs.setString(
    _key,
    jsonEncode([for (final track in tracks) track.toJson()]),
  );
}
