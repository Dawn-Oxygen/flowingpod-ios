import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:wmusic/core/api/api_exception.dart';
import 'package:wmusic/core/api/netease_client.dart';
import 'package:wmusic/core/api/netease_endpoints.dart';
import 'package:wmusic/core/models/json_utils.dart';
import 'package:wmusic/core/models/listen_together.dart';
import 'package:wmusic/core/models/media_track.dart';
import 'package:wmusic/core/models/netease_cloud.dart';
import 'package:wmusic/core/models/netease_discovery.dart';
import 'package:wmusic/core/models/netease_event.dart';
import 'package:wmusic/core/models/netease_message.dart';
import 'package:wmusic/core/models/netease_mv.dart';
import 'package:wmusic/core/models/netease_notice.dart';
import 'package:wmusic/core/models/netease_playlist.dart';
import 'package:wmusic/core/models/netease_quality.dart';
import 'package:wmusic/core/models/netease_radio.dart';
import 'package:wmusic/core/models/netease_user.dart';
import 'package:wmusic/core/models/paged_result.dart';
import 'package:wmusic/core/models/song_lyric.dart';
import 'package:wmusic/core/utils/secure_url.dart';

enum NeteaseQrStatus { waiting, scanned, expired, success, failed }

class NeteaseQrResult {
  const NeteaseQrResult(this.status, {this.message});

  final NeteaseQrStatus status;
  final String? message;
}

/// A resolved stream together with the quality the backend actually served.
class NeteaseSongUrl {
  const NeteaseSongUrl({required this.url, required this.level});

  final String url;

  /// Quality delivered by the API; `null` when the value is not recognised.
  final NeteaseQuality? level;
}

/// NetEase account, search, song and playlist operations.
///
/// Every request goes straight to the web API through [NeteaseClient], which
/// encrypts it locally; no intermediate service is involved.
class NeteaseRepository {
  NeteaseRepository(this._client);

  final NeteaseClient _client;

  static const int pageSize = 30;

  /// Highest level a song was observed to support, so opening the quality
  /// sheet again does not probe the API from scratch.
  final Map<String, List<NeteaseQuality>> _qualityCache = {};

  /// Lyrics already fetched, so toggling the lyrics view does not refetch.
  final Map<int, SongLyric> _lyricCache = {};

  /// Built-in square categories used while the online category list endpoint
  /// (`/playlist/catlist`) is offline. Group numbers mirror the model's
  /// `labelOfGroup`: 0 语种 / 1 风格 / 2 场景 / 3 情感 / 4 主题.
  static const List<NeteasePlaylistCategory> _builtinPlaylistCategories = [
    NeteasePlaylistCategory(name: '华语', category: 0, hot: true),
    NeteasePlaylistCategory(name: '欧美', category: 0, hot: true),
    NeteasePlaylistCategory(name: '日语', category: 0),
    NeteasePlaylistCategory(name: '韩语', category: 0),
    NeteasePlaylistCategory(name: '粤语', category: 0),
    NeteasePlaylistCategory(name: '流行', category: 1, hot: true),
    NeteasePlaylistCategory(name: '摇滚', category: 1),
    NeteasePlaylistCategory(name: '民谣', category: 1),
    NeteasePlaylistCategory(name: '电子', category: 1),
    NeteasePlaylistCategory(name: '轻音乐', category: 1),
    NeteasePlaylistCategory(name: 'R&B/Soul', category: 1),
    NeteasePlaylistCategory(name: '深夜', category: 2),
    NeteasePlaylistCategory(name: '下午茶', category: 2),
    NeteasePlaylistCategory(name: '通勤', category: 2),
    NeteasePlaylistCategory(name: '运动', category: 2),
    NeteasePlaylistCategory(name: '学习', category: 2),
    NeteasePlaylistCategory(name: '感伤', category: 3),
    NeteasePlaylistCategory(name: '治愈', category: 3),
    NeteasePlaylistCategory(name: '开心', category: 3),
    NeteasePlaylistCategory(name: '清新', category: 3),
    NeteasePlaylistCategory(name: '怀旧', category: 4),
    NeteasePlaylistCategory(name: '影视原声', category: 4),
    NeteasePlaylistCategory(name: 'ACG', category: 4),
    NeteasePlaylistCategory(name: '官方', category: 4),
  ];

  bool get isLoggedIn => _client.isLoggedIn;

  // --- Account ------------------------------------------------------------

  Future<NeteaseUser?> fetchCurrentUser() async {
    if (!isLoggedIn) return null;
    final response = _client.expectOk(
      await _client.request(NeteaseEndpoints.account, requireLogin: true),
      NeteaseEndpoints.account,
    );
    final profile = response['profile'];
    if (profile is! Map) return null;
    return NeteaseUser.fromProfile(
      profile.map((key, value) => MapEntry('$key', value)),
    );
  }

  Future<void> logout() async {
    try {
      if (isLoggedIn) {
        await _client.request(NeteaseEndpoints.logout);
      }
    } catch (_) {
      // The remote session is best-effort; local cookies are cleared below.
    } finally {
      _qualityCache.clear();
      await _client.cookies.clear();
    }
  }

  /// Drops probe results whose availability depends on the signed-in account
  /// (VIP levels change after login or logout).
  void clearQualityCache() => _qualityCache.clear();

  // --- QR login -----------------------------------------------------------

  Future<String> createQrKey() async {
    final response = _client.expectOk(
      await _client.request(NeteaseEndpoints.qrKey, data: const {'type': 3}),
      NeteaseEndpoints.qrKey,
    );
    final key = JsonUtils.string(response['unikey']);
    if (key.isEmpty) {
      throw const ApiException(
        code: -1,
        message: '无法获取网易云登录二维码',
        path: NeteaseEndpoints.qrKey,
      );
    }
    return key;
  }

  Future<String> createQrUrl(String key) async =>
      'https://music.163.com/login?codekey=$key';

  Future<NeteaseQrResult> checkQr(String key) async {
    final response = await _client.request(
      NeteaseEndpoints.qrCheck,
      data: {'key': key, 'type': 3},
    );
    final code = JsonUtils.integer(response['code']);
    switch (code) {
      case 800:
        return const NeteaseQrResult(NeteaseQrStatus.expired);
      case 801:
        return const NeteaseQrResult(NeteaseQrStatus.waiting);
      case 802:
        return const NeteaseQrResult(NeteaseQrStatus.scanned);
      case 803:
        await _storeLoginCookie(response);
        if (!isLoggedIn) {
          return const NeteaseQrResult(
            NeteaseQrStatus.failed,
            message: '登录信息解析失败，请重试',
          );
        }
        return const NeteaseQrResult(NeteaseQrStatus.success);
      default:
        return NeteaseQrResult(
          NeteaseQrStatus.failed,
          message: JsonUtils.string(
            response['message'] ?? response['msg'],
            fallback: '二维码登录失败，请重试',
          ),
        );
    }
  }

  // --- Phone login --------------------------------------------------------

  Future<void> sendSmsCode(String phone) async {
    _client.expectOk(
      await _client.request(
        NeteaseEndpoints.smsSend,
        data: {
          'ctcode': '86',
          'secrete': 'music_middleuser_pclogin',
          'cellphone': phone,
        },
      ),
      NeteaseEndpoints.smsSend,
    );
  }

  Future<void> loginWithSmsCode({
    required String phone,
    required String code,
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.smsLogin,
        data: {
          'type': '1',
          'https': 'true',
          'phone': phone,
          'countrycode': '86',
          'captcha': code,
          'remember': 'true',
        },
      ),
      NeteaseEndpoints.smsLogin,
    );
    await _storeLoginCookie(response);
    if (!isLoggedIn) {
      throw const ApiException(
        code: -1,
        message: '手机号登录失败，请检查验证码',
        path: NeteaseEndpoints.smsLogin,
      );
    }
  }

  // --- Password / cookie login ---------------------------------------------

  /// Logs in with a NetEase account (email / phone) and password.
  ///
  /// The eapi endpoint expects the MD5 hex of the password; the plain text
  /// never leaves the device.
  Future<void> loginWithPassword({
    required String account,
    required String password,
  }) async {
    final trimmed = account.trim();
    if (trimmed.isEmpty || password.isEmpty) {
      throw const ApiException(code: -1, message: '请输入账号和密码');
    }
    final hashed = crypto.md5.convert(utf8.encode(password)).toString();
    final path = NeteaseEndpoints.passwordLoginApi;
    final response = await _client.requestEapi(
      path,
      data: {
        'type': '0',
        'https': 'true',
        'username': trimmed,
        'password': hashed,
        'rememberLogin': 'true',
      },
      includeAccount: false,
    );
    final code = JsonUtils.integer(response['code'], fallback: 200);
    if (code == 502 || code == 501) {
      throw ApiException(code: 502, message: '账号或密码错误', path: path);
    }
    if (code != 200) {
      throw ApiException(
        code: code,
        message: JsonUtils.string(
          response['message'] ?? response['msg'],
          fallback: '账号或密码错误',
        ),
        path: path,
      );
    }
    await _storeLoginCookie(response);
    if (!isLoggedIn) {
      throw ApiException(
        code: -1,
        message: '登录失败，请检查账号和密码',
        path: path,
      );
    }
  }

  /// Imports a cookie header copied from a signed-in music.163.com session.
  Future<void> loginWithCookie(String rawCookie) =>
      _client.cookies.importCookieHeader(rawCookie);

  // --- Search -------------------------------------------------------------

  Future<PagedResult<MediaTrack>> searchSongs({
    required String keyword,
    int page = 1,
    bool includeAccount = true,
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.search,
        includeAccount: includeAccount,
        data: {
          's': keyword,
          'type': 1,
          'limit': pageSize,
          'offset': (page - 1) * pageSize,
          'total': true,
        },
      ),
      NeteaseEndpoints.search,
    );
    final result = JsonUtils.map(response['result']);
    final songs = JsonUtils.list(result['songs']);
    final total = JsonUtils.integer(result['songCount']);
    final offset = (page - 1) * pageSize;
    return PagedResult(
      items: [
        for (final song in songs)
          if (JsonUtils.integer(song['id']) > 0) _toTrack(song),
      ],
      page: page,
      hasMore: songs.isNotEmpty && offset + songs.length < total,
      total: total,
    );
  }

  Future<List<String>> suggest(
    String keyword, {
    bool includeAccount = true,
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.searchSuggest,
        includeAccount: includeAccount,
        data: {'s': keyword},
      ),
      NeteaseEndpoints.searchSuggest,
    );
    final result = JsonUtils.map(response['result']);
    final suggestions = <String>[];
    void add(String text) {
      final trimmed = text.trim();
      if (trimmed.isEmpty || suggestions.contains(trimmed)) return;
      suggestions.add(trimmed);
    }

    for (final item in JsonUtils.list(result['allMatch'])) {
      add(JsonUtils.string(item['keyword']));
    }
    for (final item in JsonUtils.list(result['songs'])) {
      add(JsonUtils.string(item['name']));
    }
    for (final item in JsonUtils.list(result['artists'])) {
      add(JsonUtils.string(item['name']));
    }
    for (final item in JsonUtils.list(result['albums'])) {
      add(JsonUtils.string(item['name']));
    }
    return suggestions.take(10).toList();
  }

  /// 搜索歌词（`type = 1006`），返回歌曲与命中的歌词片段。
  Future<List<NeteaseLyricSearchItem>> searchLyrics(
    String keyword, {
    int page = 1,
    bool includeAccount = true,
  }) async {
    final result = await _typedSearch(keyword, 1006, page, includeAccount);
    final raw = JsonUtils.list(result['songs']).isNotEmpty
        ? JsonUtils.list(result['songs'])
        : JsonUtils.list(result['lyrics']);
    final items = <NeteaseLyricSearchItem>[];
    for (final item in raw) {
      final track = _toTrack(item);
      if (track.songId <= 0) continue;
      items.add(
        NeteaseLyricSearchItem(
          track: track,
          lyric: NeteaseLyricSearchItem.plainSnippet(
            JsonUtils.string(
              item['lyric'] ?? item['lyricSnippet'] ?? item['content'],
            ),
          ),
        ),
      );
    }
    return items;
  }

  /// 搜索页默认关键词（`/api/search/defaultkeyword/get`，eapi）。
  Future<String> fetchDefaultSearchKeyword() async {
    final path = NeteaseEndpoints.searchDefaultApi;
    final response = _client.expectOk(
      await _client.requestEapi(path, data: const {}),
      path,
    );
    final data = JsonUtils.map(response['data']);
    return JsonUtils.string(
      data['realkeyword'] ??
          data['showKeyword'] ??
          response['realkeyword'] ??
          response['showKeyword'],
    ).trim();
  }

  // --- Songs --------------------------------------------------------------

  /// Resolves a playable URL at [quality].
  ///
  /// The API downgrades the request when the level is not available for the
  /// song, so the [NeteaseSongUrl.level] of the result names the quality that
  /// was actually delivered.
  Future<NeteaseSongUrl?> fetchSongUrl(
    int songId, {
    NeteaseQuality quality = NeteaseQuality.exhigh,
    bool includeAccount = true,
  }) async {
    NeteaseSongUrl? parseFrom(List<dynamic> data) {
      if (data.isEmpty) return null;
      final first = data.first;
      final url = JsonUtils.string(first['url']);
      if (url.isEmpty) return null;
      return NeteaseSongUrl(
        url: SecureUrl.ensureHttps(url)!,
        level: NeteaseQuality.fromApiValue(
          JsonUtils.string(first['level'], fallback: quality.apiValue),
        ),
      );
    }

    final ids = jsonEncode(['$songId']);
    final v1Data = {
      'ids': ids,
      'level': quality.apiValue,
      'encodeType': 'flac',
    };

    // One transport attempt: a risk-control rejection (`-460`, `-2`, …) or an
    // empty URL returns null so the next transport can be tried. This is the
    // difference between "无法播放" and a stream: NetEase's `-460` is bound to
    // the eapi client fingerprint, not the account itself.
    Future<NeteaseSongUrl?> attempt(
      String path,
      Future<Map<String, dynamic>> Function() send,
    ) async {
      try {
        final response = _client.expectOk(await send(), path);
        return parseFrom(JsonUtils.list(response['data']));
      } on ApiException {
        return null;
      }
    }

    // 1) weapi /song/enhance/player/url/v1. The web channel skips the
    //    client-fingerprint risk control and serves the same quality levels.
    final web = await attempt(
      NeteaseEndpoints.songUrlV1Web,
      () => _client.request(
        NeteaseEndpoints.songUrlV1Web,
        includeAccount: includeAccount,
        data: v1Data,
      ),
    );
    if (web != null) return web;

    // 2) eapi /api/song/enhance/player/url/v1 — works for guest requests and
    //    whenever the web route is rejected.
    final eapi = await attempt(
      NeteaseEndpoints.songUrlV1,
      () => _client.requestEapi(
        NeteaseEndpoints.songUrlV1,
        includeAccount: includeAccount,
        data: v1Data,
      ),
    );
    if (eapi != null) return eapi;

    // 3) Legacy weapi /song/enhance/player/url selected by bitrate.
    return attempt(
      NeteaseEndpoints.songUrlLegacy,
      () => _client.request(
        NeteaseEndpoints.songUrlLegacy,
        includeAccount: includeAccount,
        data: {'ids': ids, 'br': _bitrateFor(quality)},
      ),
    );
  }

  /// `br` (bitrate in bps) the legacy weapi route expects for a [quality].
  int _bitrateFor(NeteaseQuality quality) => switch (quality) {
    NeteaseQuality.standard => 128000,
    NeteaseQuality.exhigh => 320000,
    NeteaseQuality.lossless || NeteaseQuality.hires => 999000,
    _ => 320000,
  };

  /// Levels a song can be played at, from 标准 up to the highest one the
  /// backend reports.
  ///
  /// The highest level is discovered by requesting the top of the ladder: the
  /// API answers with the best level it can deliver, so a single probe is
  /// usually enough. Lower levels are tried only when the request itself fails.
  Future<List<NeteaseQuality>> fetchAvailableQualities(
    int songId, {
    bool includeAccount = true,
  }) async {
    final cacheKey = '$songId:$includeAccount';
    final cached = _qualityCache[cacheKey];
    if (cached != null) return cached;

    for (final quality in NeteaseQuality.values.reversed) {
      try {
        final result = await fetchSongUrl(
          songId,
          quality: quality,
          includeAccount: includeAccount,
        );
        if (result == null) continue;
        final highest = result.level ?? quality;
        final available = [
          for (final level in NeteaseQuality.values)
            if (level.index <= highest.index) level,
        ];
        _qualityCache[cacheKey] = available;
        return available;
      } on ApiException {
        // Unsupported levels are skipped in favour of the next one down.
      }
    }
    return const [];
  }

  Future<SongLyric> fetchLyric(int songId) async {
    final cached = _lyricCache[songId];
    if (cached != null) return cached;

    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.lyricNew,
        data: {
          'id': songId,
          'cp': false,
          'tv': 0,
          'lv': 0,
          'rv': 0,
          'kv': 0,
          'yv': 0,
          'ytv': 0,
          'yrv': 0,
        },
      ),
      NeteaseEndpoints.lyricNew,
    );
    final lyric = SongLyric.parse(
      lrc: JsonUtils.string(JsonUtils.map(response['lrc'])['lyric']),
      translation: JsonUtils.string(JsonUtils.map(response['tlyric'])['lyric']),
      yrc: JsonUtils.string(JsonUtils.map(response['yrc'])['lyric']),
      romanization: JsonUtils.string(
        JsonUtils.map(response['romalrc'])['lyric'],
      ),
    );
    _lyricCache[songId] = lyric;
    return lyric;
  }

  Future<void> likeSong(int songId, {required bool like}) async {
    _client.expectOk(
      await _client.request(
        NeteaseEndpoints.like,
        data: {
          'alg': 'itembased',
          'trackId': songId,
          'like': like,
          'time': '3',
        },
        requireLogin: true,
      ),
      NeteaseEndpoints.like,
    );
  }

  // --- Personal FM (私人漫游) ---------------------------------------------

  /// The next batch of the signed-in account's 私人漫游 (personal FM).
  ///
  /// The API returns a handful of songs per request (usually three), picked
  /// from the account's listening taste. Asking again yields the next batch,
  /// so callers append the result to keep the radio going.
  Future<List<MediaTrack>> fetchPersonalFm() async {
    final response = _client.expectOk(
      await _client.request(NeteaseEndpoints.personalFm, requireLogin: true),
      NeteaseEndpoints.personalFm,
    );
    return [
      for (final song in JsonUtils.list(response['data']))
        if (JsonUtils.integer(song['id']) > 0) _toTrack(song),
    ];
  }

  // --- Discovery (推荐与榜单) ---------------------------------------------

  /// Official personalised playlist recommendations on the home feed.
  Future<List<NeteasePlaylist>> fetchRecommendedPlaylists({
    int limit = 12,
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.personalizedPlaylists,
        data: {'limit': limit},
      ),
      NeteaseEndpoints.personalizedPlaylists,
    );
    return [
      for (final item in JsonUtils.list(response['result']))
        if (JsonUtils.integer(item['id']) > 0) NeteasePlaylist.fromJson(item),
    ];
  }

  /// Playlists recommended to the signed-in account for today.
  Future<List<NeteasePlaylist>> fetchDailyRecommendPlaylists() async {
    final path = NeteaseEndpoints.recommendResource;
    final response = _client.expectOk(
      await _client.request(path, data: const {}, requireLogin: true),
      path,
    );
    final raw = JsonUtils.list(response['recommend']).isNotEmpty
        ? JsonUtils.list(response['recommend'])
        : JsonUtils.list(JsonUtils.map(response['data'])['recommend']);
    return [
      for (final item in raw)
        if (JsonUtils.integer(item['id']) > 0) NeteasePlaylist.fromJson(item),
    ];
  }

  /// Today's personalised daily songs; requires a signed-in NetEase account.
  Future<List<MediaTrack>> fetchDailyRecommendSongs() async {
    final path = NeteaseEndpoints.dailyRecommendSongs;
    final response = _client.expectOk(
      await _client.request(path, data: const {}, requireLogin: true),
      path,
    );
    final data = JsonUtils.map(response['data']);
    final raw = JsonUtils.list(data['dailySongs']).isNotEmpty
        ? JsonUtils.list(data['dailySongs'])
        : JsonUtils.list(response['recommend']);
    return [
      for (final song in raw)
        if (JsonUtils.integer(song['id']) > 0) _toTrack(song),
    ];
  }

  /// NetEase official rankings (飙升榜, 新歌榜, etc.).
  Future<List<NeteasePlaylist>> fetchToplists() async {
    final response = _client.expectOk(
      await _client.request(NeteaseEndpoints.toplistDetail, data: const {}),
      NeteaseEndpoints.toplistDetail,
    );
    return [
      for (final item in JsonUtils.list(response['list']))
        if (JsonUtils.integer(item['id']) > 0) NeteasePlaylist.fromJson(item),
    ];
  }

  /// 歌单广场分类（语种 / 风格 / 场景 / 情感 / 主题）。
  ///
  /// 旧的 weapi `/playlist/catlist` 已被网易云下线（404），这里回退到一
  /// 组内置常用分类，保证广场分类栏仍可用。
  Future<List<NeteasePlaylistCategory>> fetchPlaylistCategories() async {
    return _builtinPlaylistCategories;
  }

  /// 歌单广场按分类分页的歌单；[order] 为 `hot`（最热）或 `new`（最新）。
  ///
  /// 走 eapi `/api/playlist/list`（旧的 weapi `/top/playlist` 已下线）。
  Future<PagedResult<NeteasePlaylist>> fetchCategoryPlaylists({
    String category = '全部',
    int page = 1,
    int pageSize = 30,
    String order = 'hot',
  }) async {
    final path = NeteaseEndpoints.playlistListApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'cat': category,
          'order': order,
          'limit': pageSize,
          'offset': (page - 1) * pageSize,
          'total': true,
        },
      ),
      path,
    );
    final raw = JsonUtils.list(response['playlists']);
    final total = JsonUtils.integer(response['total']);
    final offset = (page - 1) * pageSize;
    final hasMore = response.containsKey('more')
        ? JsonUtils.boolean(response['more'])
        : (total > 0 && offset + raw.length < total);
    return PagedResult(
      items: [
        for (final item in raw)
          if (JsonUtils.integer(item['id']) > 0) NeteasePlaylist.fromJson(item),
      ],
      page: page,
      hasMore: hasMore && raw.isNotEmpty,
      total: total,
    );
  }

  /// 新歌速递（最新上线的歌曲）。
  Future<List<MediaTrack>> fetchNewSongs({int limit = 30}) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.newSongs,
        data: {'limit': limit, 'type': 'recommend'},
      ),
      NeteaseEndpoints.newSongs,
    );
    final tracks = <MediaTrack>[];
    for (final item in JsonUtils.list(response['result'])) {
      final song = JsonUtils.map(item['song']);
      final source = song.isNotEmpty ? song : item;
      var track = _toTrack(source);
      if (track.songId <= 0) continue;
      final picUrl = JsonUtils.string(item['picUrl']);
      if (track.cover.isEmpty && picUrl.isNotEmpty) {
        track = track.copyWith(cover: picUrl);
      }
      tracks.add(track);
    }
    return tracks;
  }

  /// 新碟上架（`/top/album` 的 `type=new`）。
  Future<List<NeteaseAlbumCard>> fetchNewAlbums({
    int limit = 30,
    int offset = 0,
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.newAlbums,
        data: {
          'type': 'new',
          'area': 'ALL',
          'limit': limit,
          'offset': offset,
          'total': true,
        },
      ),
      NeteaseEndpoints.newAlbums,
    );
    final raw = JsonUtils.list(response['albums']).isNotEmpty
        ? JsonUtils.list(response['albums'])
        : JsonUtils.list(JsonUtils.map(response['data'])['albums']);
    return [
      for (final item in raw)
        if (JsonUtils.integer(item['id']) > 0) NeteaseAlbumCard.fromJson(item),
    ];
  }

  // --- Artists & albums ---------------------------------------------------

  Future<NeteaseArtistDetail> fetchArtistDetail(int artistId) async {
    final path = NeteaseEndpoints.artistDetail;
    final response = _client.expectOk(
      await _client.request(path, data: {'id': artistId, 'limit': 50}),
      path,
    );
    final inner = JsonUtils.map(response['data']);
    final artistJson = JsonUtils.map(response['artist']).isNotEmpty
        ? JsonUtils.map(response['artist'])
        : JsonUtils.map(inner['artist']);
    final hotJson = JsonUtils.list(response['hotSongs']).isNotEmpty
        ? JsonUtils.list(response['hotSongs'])
        : JsonUtils.list(inner['hotSongs']);
    return NeteaseArtistDetail(
      artist: NeteaseArtistCard.fromJson(artistJson),
      hotSongs: [
        for (final song in hotJson)
          if (JsonUtils.integer(song['id']) > 0) _toTrack(song),
      ],
    );
  }

  Future<List<NeteaseAlbumCard>> fetchArtistAlbums(
    int artistId, {
    int page = 1,
    int pageSize = 30,
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.artistAlbums,
        data: {
          'id': artistId,
          'limit': pageSize,
          'offset': (page - 1) * pageSize,
        },
      ),
      NeteaseEndpoints.artistAlbums,
    );
    return [
      for (final album in JsonUtils.list(response['hotAlbums']))
        if (JsonUtils.integer(album['id']) > 0) NeteaseAlbumCard.fromJson(album),
    ];
  }

  /// 歌手全部歌曲（`/artist/songs` 分页，`order` 可为 `hot` / `time`）。
  Future<PagedResult<MediaTrack>> fetchArtistSongs(
    int artistId, {
    int page = 1,
    int pageSize = 50,
    String order = 'hot',
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.artistSongs,
        data: {
          'id': artistId,
          'order': order,
          'limit': pageSize,
          'offset': (page - 1) * pageSize,
        },
      ),
      NeteaseEndpoints.artistSongs,
    );
    final raw = JsonUtils.list(response['songs']);
    final total = JsonUtils.integer(response['total']);
    final offset = (page - 1) * pageSize;
    final hasMore = response.containsKey('more')
        ? JsonUtils.boolean(response['more'])
        : (total > 0 && offset + raw.length < total);
    return PagedResult(
      items: [
        for (final song in raw)
          if (JsonUtils.integer(song['id']) > 0) _toTrack(song),
      ],
      page: page,
      hasMore: hasMore && raw.isNotEmpty,
      total: total,
    );
  }

  Future<NeteaseAlbumDetail> fetchAlbumDetail(int albumId) async {
    final path = NeteaseEndpoints.albumDetail;
    final response = _client.expectOk(
      await _client.request(path, data: {'id': albumId}),
      path,
    );
    return NeteaseAlbumDetail(
      album: NeteaseAlbumCard.fromJson(JsonUtils.map(response['album'])),
      tracks: [
        for (final song in JsonUtils.list(response['songs']))
          if (JsonUtils.integer(song['id']) > 0) _toTrack(song),
      ],
    );
  }

  // --- Comments -----------------------------------------------------------

  /// Reads comments of one resource by threadId (`R_SO_4_...` / `A_PL_0_...`).
  /// When [sortType] is provided (99 推荐 / 2 最热 / 3 最新), queries the v2
  /// comment feed via eapi; otherwise uses the classic weapi feed.
  Future<List<NeteaseComment>> fetchComments({
    required CommentResourceType type,
    required int resourceId,
    int page = 1,
    int pageSize = 20,
    int? sortType,
    String? cursor,
    String? threadId,
  }) async {
    final effectiveThreadId = threadId ?? '${type.threadPrefix}$resourceId';
    if (sortType != null) {
      final effectiveSort = sortType == 1 ? 99 : sortType;
      final offset = (page - 1) * pageSize;
      final path = NeteaseEndpoints.commentNewApi;
      final response = _client.expectOk(
        await _client.requestEapi(
          path,
          data: {
            'rid': resourceId,
            'threadId': effectiveThreadId,
            'pageNo': page,
            'showInner': 'true',
            'pageSize': pageSize,
            'cursor': cursor ?? (effectiveSort == 2 ? 'normalHot#$offset' : '$offset'),
            'sortType': effectiveSort,
          },
        ),
        path,
      );
      final body = JsonUtils.map(response['data']).isNotEmpty
          ? JsonUtils.map(response['data'])
          : response;
      return [
        for (final item in JsonUtils.list(body['comments']))
          NeteaseComment.fromJson(item),
      ];
    }
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.resourceCommentsThread(effectiveThreadId),
        data: {
          'rid': resourceId,
          'threadId': effectiveThreadId,
          'limit': pageSize,
          'offset': (page - 1) * pageSize,
          'beforeTime': 0,
        },
      ),
      NeteaseEndpoints.resourceCommentsThread(effectiveThreadId),
    );
    final body = JsonUtils.map(response['data']).isNotEmpty
        ? JsonUtils.map(response['data'])
        : response;
    return [
      for (final item in JsonUtils.list(body['comments']))
        NeteaseComment.fromJson(item),
    ];
  }

  /// Likes (`like: true`) or removes a like from one comment. Login required.
  Future<void> likeComment({
    required CommentResourceType type,
    required int resourceId,
    required int commentId,
    required bool like,
    String? threadId,
  }) async {
    final path = like
        ? NeteaseEndpoints.commentLike
        : NeteaseEndpoints.commentUnlike;
    _client.expectOk(
      await _client.request(
        path,
        data: {
          'threadId': threadId ?? '${type.threadPrefix}$resourceId',
          'commentId': commentId,
        },
        requireLogin: true,
      ),
      path,
    );
  }

  /// Posts a new comment or, when [replyToCommentId] is set, replies to an
  /// existing comment on [type] resource [resourceId]. Login required.
  Future<NeteaseComment?> sendComment({
    required CommentResourceType type,
    required int resourceId,
    required String content,
    int? replyToCommentId,
    String? threadId,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw const ApiException(code: -1, message: '评论内容不能为空');
    }
    final effectiveThreadId = threadId ?? '${type.threadPrefix}$resourceId';
    final path = replyToCommentId == null
        ? NeteaseEndpoints.commentAdd
        : NeteaseEndpoints.commentReply;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {
          'threadId': effectiveThreadId,
          'content': trimmed,
          'commentId': ?replyToCommentId,
        },
        requireLogin: true,
      ),
      path,
    );
    final comment = JsonUtils.map(JsonUtils.map(response['data'])['comment']);
    if (comment.isNotEmpty) return NeteaseComment.fromJson(comment);
    final id = JsonUtils.integer(
      JsonUtils.map(response['data'])['commentId'],
    );
    return id > 0
        ? NeteaseComment(commentId: id, content: trimmed)
        : null;
  }

  // --- Similar songs / hot search / subscribe / cloud / FM trash ----------

  Future<List<MediaTrack>> fetchSimilarSongs(
    int songId, {
    int limit = 50,
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.simiSong,
        data: {'songid': songId, 'limit': limit, 'offset': 0},
      ),
      NeteaseEndpoints.simiSong,
    );
    return [
      for (final song in JsonUtils.list(response['songs']))
        if (JsonUtils.integer(song['id']) > 0) _toTrack(song),
    ];
  }

  Future<List<NeteaseHotSearchItem>> fetchHotSearches() async {
    final response = _client.expectOk(
      await _client.request(NeteaseEndpoints.hotSearchDetail),
      NeteaseEndpoints.hotSearchDetail,
    );
    final raw = response['data'] is List
        ? JsonUtils.list(response['data'])
        : JsonUtils.list(JsonUtils.map(response['result'])['hots']);
    final items = <NeteaseHotSearchItem>[];
    for (final item in raw) {
      final entry = NeteaseHotSearchItem.fromJson(item);
      if (entry.keyword.isNotEmpty) items.add(entry);
    }
    return items;
  }

  /// Collects (`subscribe: true`) or removes from collections one playlist.
  Future<void> subscribePlaylist(
    int playlistId, {
    required bool subscribe,
  }) async {
    final path = subscribe
        ? NeteaseEndpoints.playlistSubscribe
        : NeteaseEndpoints.playlistUnsubscribe;
    _client.expectOk(
      await _client.request(
        path,
        data: {'id': playlistId, 't': subscribe ? 1 : 2},
        requireLogin: true,
      ),
      path,
    );
  }

  /// Collects (`subscribe: true`) or removes one artist.
  Future<void> subscribeArtist(
    int artistId, {
    required bool subscribe,
  }) async {
    final path = subscribe
        ? NeteaseEndpoints.artistSub
        : NeteaseEndpoints.artistUnsub;
    _client.expectOk(
      await _client.request(
        path,
        data: {
          'artistId': artistId,
          'artistIds': '[$artistId]',
        },
        requireLogin: true,
      ),
      path,
    );
  }

  Future<bool> fetchPlaylistSubscribed(int playlistId) async {
    final detail = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.playlistDetail,
        data: {'id': playlistId, 'n': 100000, 's': 8},
      ),
      NeteaseEndpoints.playlistDetail,
    );
    return JsonUtils.boolean(
      JsonUtils.map(detail['playlist'])['subscribed'],
    );
  }

  /// Artists followed by the signed-in account.
  Future<List<NeteaseArtistCard>> fetchSubscribedArtists({
    int limit = 1000,
    int offset = 0,
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.artistSublist,
        data: {'limit': limit, 'offset': offset, 'total': true},
        requireLogin: true,
      ),
      NeteaseEndpoints.artistSublist,
    );
    return [
      for (final item in JsonUtils.list(response['artists']))
        if (JsonUtils.integer(item['id']) > 0) NeteaseArtistCard.fromJson(item),
    ];
  }

  /// Listening ranking of [userId]: `type == 1` last week (`weekData`), `type ==
  /// 0` all time (`allData`). Matches the web endpoint's convention.
  Future<List<MediaTrack>> fetchUserPlayRecord({
    required int userId,
    int type = 1,
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.userRecord,
        data: {'uid': userId, 'type': type},
      ),
      NeteaseEndpoints.userRecord,
    );
    final key = type == 1 ? 'weekData' : 'allData';
    final raw = JsonUtils.list(response[key]).isNotEmpty
        ? JsonUtils.list(response[key])
        : JsonUtils.list(response[type == 1 ? 'allData' : 'weekData']);
    return [
      for (final item in raw)
        if (JsonUtils.map(item['song']).isNotEmpty)
          _toTrack(
            JsonUtils.map(item['song']),
          ).copyWith(playCount: JsonUtils.integer(item['playCount'])),
    ];
  }

  /// Public profile of [userId] with follow/follower counts.
  Future<NeteaseUserDetail> fetchUserDetail(int userId) async {
    final path = NeteaseEndpoints.userDetail(userId);
    final response = _client.expectOk(
      await _client.request(path),
      path,
    );
    return NeteaseUserDetail.fromJson(response);
  }

  /// Ids of all artists followed by the signed-in account.
  Future<Set<int>> fetchSubscribedArtistIds() async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.artistSublist,
        data: {'limit': 1000, 'offset': 0, 'total': true},
        requireLogin: true,
      ),
      NeteaseEndpoints.artistSublist,
    );
    return {
      for (final item in JsonUtils.list(response['artists']))
        if (JsonUtils.integer(item['id']) > 0) JsonUtils.integer(item['id']),
    };
  }

  /// 网易云盘歌曲（按添加时间倒序分页）。云盘条目本身不含播放地址，播放器会
  /// 按映射出的歌曲 id 走标准歌曲地址接口。
  Future<List<MediaTrack>> fetchUserCloud({
    int limit = 30,
    int offset = 0,
  }) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.userCloud,
        data: {'limit': limit, 'offset': offset},
        requireLogin: true,
      ),
      NeteaseEndpoints.userCloud,
    );
    final tracks = <MediaTrack>[];
    for (final item in JsonUtils.list(response['data'])) {
      final simple = JsonUtils.map(item['simpleSong']);
      if (simple.isNotEmpty && JsonUtils.integer(simple['id']) > 0) {
        tracks.add(_toTrack(simple));
        continue;
      }
      final id = JsonUtils.integer(item['songId']);
      if (id <= 0) continue;
      tracks.add(
        MediaTrack(
          songId: id,
          title: JsonUtils.string(
            item['songName'],
            fallback: JsonUtils.string(item['fileName'], fallback: '云盘歌曲'),
          ),
          artist: JsonUtils.string(item['artist'], fallback: '未知歌手'),
          albumName: JsonUtils.string(item['album']),
          cover: '',
          duration: Duration.zero,
        ),
      );
    }
    return tracks;
  }

  /// 删除云盘歌曲（[songIds] 为云盘条目映射的歌曲 id）。
  Future<void> deleteCloudSongs(List<int> songIds) async {
    if (songIds.isEmpty) return;
    final path = NeteaseEndpoints.cloudDeleteApi;
    _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'songIds': [for (final id in songIds) '$id'],
        },
        requireLogin: true,
      ),
      path,
    );
  }

  // --- 云盘上传与匹配 ---------------------------------------------------------

  /// 检查云盘文件是否需要上传（`/api/cloud/upload/check`，eapi）。
  Future<CloudUploadCheck> checkCloudUpload({
    required String md5,
    required int length,
    String ext = '',
    int bitrate = 999000,
  }) async {
    final path = NeteaseEndpoints.cloudUploadCheckApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'bitrate': '$bitrate',
          'ext': ext,
          'length': length,
          'md5': md5,
          'songId': '0',
          'version': 1,
        },
        requireLogin: true,
      ),
      path,
    );
    return CloudUploadCheck.fromJson(response);
  }

  /// 分配云盘上传的 NOS 令牌（`/nos/token/alloc`，weapi）。
  Future<CloudUploadToken> allocCloudUploadToken({
    required String filename,
    required String md5,
    required String ext,
  }) async {
    final dot = filename.lastIndexOf('.');
    final stem = dot > 0 ? filename.substring(0, dot) : filename;
    final cleanName = stem.replaceAll(' ', '').replaceAll('.', '_');
    final path = NeteaseEndpoints.cloudUploadToken;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {
          'bucket': NeteaseEndpoints.cloudBucket,
          'ext': ext,
          'filename': cleanName,
          'local': false,
          'nos_product': 3,
          'type': 'audio',
          'md5': md5,
        },
        requireLogin: true,
      ),
      path,
    );
    final token = CloudUploadToken.fromJson(response);
    if (token.objectKey.isEmpty || token.token.isEmpty) {
      throw ApiException(
        code: -1,
        message: '无法获取云盘上传令牌，请稍后重试',
        path: path,
      );
    }
    return token;
  }

  /// 提交云盘上传信息（`/api/upload/cloud/info/v2`，eapi），返回云盘歌曲 id。
  Future<int> submitCloudUploadInfo({
    required String resourceId,
    required String songId,
    required String md5,
    required String filename,
    required String title,
    required String artist,
    required String album,
  }) async {
    final path = NeteaseEndpoints.cloudUploadInfoApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'resourceId': resourceId,
          'songid': songId,
          'md5': md5,
          'filename': filename,
          'song': _cloudText(title),
          'artist': _cloudText(artist),
          'album': _cloudText(album),
        },
        requireLogin: true,
      ),
      path,
    );
    return JsonUtils.integer(response['songId']);
  }

  /// 发布云盘资源（`/api/cloud/pub/v2`，eapi）。
  Future<void> publishCloudSong(int songId) async {
    final path = NeteaseEndpoints.cloudPubApi;
    _client.expectOk(
      await _client.requestEapi(
        path,
        data: {'songid': '$songId'},
        requireLogin: true,
      ),
      path,
    );
  }

  /// 将云盘歌曲 [cloudSongId] 匹配为网易云曲库中的 [adjustSongId]。
  Future<void> matchCloudSong({
    required int userId,
    required int cloudSongId,
    required int adjustSongId,
  }) async {
    final path = NeteaseEndpoints.cloudMatch;
    _client.expectOk(
      await _client.request(
        path,
        data: {
          'userId': userId,
          'songId': cloudSongId,
          'adjustSongId': adjustSongId,
        },
        requireLogin: true,
      ),
      path,
    );
  }

  // --- 动态发布与配图 ---------------------------------------------------------

  /// 申请动态配图的 NOS 上传凭证（`/nos/token/alloc`，weapi，`yyimgs` 桶）。
  Future<NeteaseEventImageToken> allocEventImageToken({
    required String filename,
    required String ext,
    required String md5,
    required int length,
  }) async {
    final path = NeteaseEndpoints.eventImageToken;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {
          'bucket': 'yyimgs',
          'ext': ext,
          'filename': filename,
          'local': 'false',
          'nos_product': '0',
          'return_body': '{"code":200,"size":"\$(ObjectSize)"}',
          'type': 'other',
        },
        requireLogin: true,
      ),
      path,
    );
    final result = JsonUtils.map(response['result']);
    final body = result.isNotEmpty ? result : JsonUtils.map(response['data']);
    final token = NeteaseEventImageToken(
      bucket: JsonUtils.string(body['bucket'], fallback: 'yyimgs'),
      docId: JsonUtils.string(body['docId']),
      objectKey: JsonUtils.string(body['objectKey']),
      token: JsonUtils.string(body['token']),
    );
    if (token.objectKey.isEmpty || token.token.isEmpty || token.docId.isEmpty) {
      throw ApiException(code: -1, message: '无法获取图片上传凭证', path: path);
    }
    return token;
  }

  /// 将已上传到 NOS 的图片登记为动态配图（`/upload/event/img/v1`，weapi）。
  Future<NeteaseEventPicture> registerEventImage({
    required String imgId,
    required String format,
  }) async {
    final path = NeteaseEndpoints.eventImageRegister;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {'imgid': imgId, 'format': format},
        requireLogin: true,
      ),
      path,
    );
    final picInfo = JsonUtils.map(response['picInfo']);
    if (picInfo.isEmpty) {
      throw ApiException(code: -1, message: '图片登记失败', path: path);
    }
    final subtype = JsonUtils.string(response['picSubtype']);
    return NeteaseEventPicture.fromJson(
      {
        ...picInfo,
        if (subtype.isNotEmpty) 'format': subtype,
      },
      fallbackFormat: format,
    );
  }

  /// 发布动态（支持纯文本与配图，`/share/friends/resource`）；返回动态 id。
  Future<int> publishEvent({
    required String text,
    List<NeteaseEventPicture> pictures = const [],
    int? songId,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && pictures.isEmpty && songId == null) {
      throw const ApiException(code: -1, message: '写点什么或选择图片再发布吧');
    }
    final params = <String, Object?>{
      'type': songId != null ? 'song' : 'noresource',
      'msg': trimmed,
      'uuid': _eventUuid(),
      'addComment': false,
      if (songId != null) 'id': '$songId',
      if (pictures.isNotEmpty)
        'pics': jsonEncode([
          for (final picture in pictures) picture.toPicsJson(),
        ]),
    };
    Future<Map<String, dynamic>> send(bool weapi) async {
      if (weapi) {
        final path = NeteaseEndpoints.eventShareApi;
        return _client.expectOk(
          await _client.request(path, data: params, requireLogin: true),
          path,
        );
      }
      final path = NeteaseEndpoints.eventShareEapi;
      return _client.expectOk(
        await _client.requestEapi(path, data: params, requireLogin: true),
        path,
      );
    }

    // 带图或纯文本时网页版 weapi 更稳，失败后再用另一套加密兜底。
    final weapiFirst = pictures.isNotEmpty || songId == null;
    Map<String, dynamic>? response;
    ApiException? firstError;
    try {
      response = await send(weapiFirst);
    } on ApiException catch (error) {
      firstError = error;
      try {
        response = await send(!weapiFirst);
      } on ApiException {
        throw firstError;
      }
    }
    final event = JsonUtils.map(response['event']);
    return JsonUtils.integer(event['id'] ?? response['id']);
  }

  String _eventUuid() {
    final random = Random();
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  // --- 一起听 (Listen Together) ----------------------------------------------

  /// 当前账号的一起听状态（是否在房间与成员列表）。
  Future<ListenTogetherStatus> fetchListenTogetherStatus() async {
    final path = NeteaseEndpoints.listenTogetherStatus;
    final response = _client.expectOk(
      await _client.request(path, data: const {}, requireLogin: true),
      path,
    );
    return ListenTogetherStatus.fromJson(response);
  }

  Future<ListenTogetherRoomPayload> createListenTogetherRoom() async {
    final path = NeteaseEndpoints.listenTogetherCreateApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: const {'refer': 'songplay_more'},
        requireLogin: true,
      ),
      path,
    );
    final payload = ListenTogetherRoomPayload.fromJson(response);
    if (payload.room == null || payload.room!.roomId.isEmpty) {
      throw ApiException(code: -1, message: '创建一起听房间失败', path: path);
    }
    return payload;
  }

  Future<ListenTogetherRoomCheck> checkListenTogetherRoom(String roomId) async {
    final path = NeteaseEndpoints.listenTogetherCheckApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {'roomId': roomId},
        requireLogin: true,
      ),
      path,
    );
    return ListenTogetherRoomCheck.fromJson(response);
  }

  Future<ListenTogetherRoomPayload> acceptListenTogetherInvitation({
    required String roomId,
    required String inviterId,
  }) async {
    final path = NeteaseEndpoints.listenTogetherAcceptApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'refer': 'inbox_invite',
          'roomId': roomId,
          'inviterId': inviterId,
        },
        requireLogin: true,
      ),
      path,
    );
    final payload = ListenTogetherRoomPayload.fromJson(response);
    if (payload.room == null || payload.room!.roomId.isEmpty) {
      throw ApiException(code: -1, message: '加入一起听房间失败', path: path);
    }
    return payload;
  }

  Future<void> endListenTogetherRoom(String roomId) async {
    final path = NeteaseEndpoints.listenTogetherEndApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {'roomId': roomId},
        requireLogin: true,
      ),
      path,
    );
    _expectListenTogetherAction(response, path, fallback: '结束一起听失败');
  }

  /// 发送心跳并返回服务端时间跨度（若返回）。
  Future<int?> sendListenTogetherHeartbeat({
    required String roomId,
    required int songId,
    required bool playing,
    required Duration progress,
  }) async {
    final path = NeteaseEndpoints.listenTogetherHeartbeatApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'roomId': roomId,
          'songId': '$songId',
          'playStatus': playing ? 'PLAY' : 'PAUSE',
          'progress': progress.inMilliseconds < 0
              ? 0
              : progress.inMilliseconds,
        },
        requireLogin: true,
      ),
      path,
    );
    _expectListenTogetherAction(response, path);
    final data = JsonUtils.map(response['data']);
    return data['timeSpan'] == null
        ? null
        : JsonUtils.integer(data['timeSpan']);
  }

  /// 上报播放指令（PLAY / PAUSE / NEXT / PREV / GOTO / PROGRESS）。
  Future<void> reportListenTogetherCommand({
    required String roomId,
    required String commandType,
    required int targetSongId,
    int formerSongId = -1,
    int progressMs = 0,
    bool playing = true,
    int clientSeq = 0,
  }) async {
    final path = NeteaseEndpoints.listenTogetherPlayCommandApi;
    final commandInfo = jsonEncode({
      'commandType': commandType,
      'progress': progressMs < 0 ? 0 : progressMs,
      'playStatus': playing ? 'PLAY' : 'PAUSE',
      'formerSongId': '$formerSongId',
      'targetSongId': '$targetSongId',
      'clientSeq': clientSeq,
    });
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {'roomId': roomId, 'commandInfo': commandInfo},
        requireLogin: true,
      ),
      path,
    );
    _expectListenTogetherAction(response, path);
  }

  /// 获取房间当前播放列表与最新播放指令。
  Future<ListenTogetherPlayback> fetchListenTogetherPlayback(
    String roomId,
  ) async {
    final path = NeteaseEndpoints.listenTogetherSyncPlaylistApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {'roomId': roomId},
        requireLogin: true,
      ),
      path,
    );
    return ListenTogetherPlayback.fromJson(response);
  }

  /// 上报房间播放列表（`REPLACE` 等）。
  Future<void> reportListenTogetherPlaylist({
    required String roomId,
    required int userId,
    required int version,
    required List<int> songIds,
    List<int>? randomSongIds,
    String commandType = 'REPLACE',
    String playMode = 'ORDER_LOOP',
  }) async {
    final path = NeteaseEndpoints.listenTogetherSyncListCommandApi;
    final playlistParam = jsonEncode({
      'commandType': commandType,
      'version': [
        {'userId': '$userId', 'version': version},
      ],
      'anchorSongId': '',
      'anchorPosition': -1,
      'playMode': playMode,
      'randomList': [for (final id in randomSongIds ?? songIds) '$id'],
      'displayList': [for (final id in songIds) '$id'],
    });
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {'roomId': roomId, 'playlistParam': playlistParam},
        requireLogin: true,
      ),
      path,
    );
    _expectListenTogetherAction(response, path);
  }

  /// 按歌曲 id 批量获取歌曲详情（一起听同步队列用）。
  Future<List<MediaTrack>> fetchSongDetails(List<int> songIds) async {
    final ids = <int>[];
    for (final id in songIds) {
      if (id > 0 && !ids.contains(id)) ids.add(id);
    }
    if (ids.isEmpty) return const [];
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.songDetail,
        data: {
          'c': jsonEncode([
            for (final id in ids) {'id': id},
          ]),
        },
      ),
      NeteaseEndpoints.songDetail,
    );
    return [
      for (final song in JsonUtils.list(response['songs']))
        if (JsonUtils.integer(song['id']) > 0) _toTrack(song),
    ];
  }

  void _expectListenTogetherAction(
    Map<String, dynamic> response,
    String path, {
    String fallback = '一起听操作未完成',
  }) {
    final data = JsonUtils.map(response['data']);
    if (JsonUtils.boolean(data['result'], fallback: true) == false ||
        JsonUtils.boolean(data['success'], fallback: true) == false) {
      throw ApiException(
        code: -1,
        message: JsonUtils.string(response['message'], fallback: fallback),
        path: path,
      );
    }
  }

  /// 云盘元数据不允许包含 `.` 和 `/`。
  String _cloudText(String value) {
    final cleaned = value.replaceAll(RegExp(r'[./]'), ' ').trim();
    return cleaned.isEmpty ? '未知' : cleaned;
  }

  /// 私人 FM 垃圾桶 / 减少推荐。
  Future<void> trashPersonalFm(int songId, {int time = 25}) async {
    _client.expectOk(
      await _client.request(
        NeteaseEndpoints.fmTrash,
        data: {'songId': songId, 'alg': 'RT', 'time': time},
        requireLogin: true,
      ),
      NeteaseEndpoints.fmTrash,
    );
  }

  // --- Typed search (歌手 / 专辑 / 歌单) -----------------------------------

  Future<List<NeteaseArtistCard>> searchArtists(
    String keyword, {
    int page = 1,
    bool includeAccount = true,
  }) async {
    final result = await _typedSearch(keyword, 100, page, includeAccount);
    return [
      for (final item in JsonUtils.list(result['artists']))
        if (JsonUtils.integer(item['id']) > 0) NeteaseArtistCard.fromJson(item),
    ];
  }

  Future<List<NeteaseAlbumCard>> searchAlbums(
    String keyword, {
    int page = 1,
    bool includeAccount = true,
  }) async {
    final result = await _typedSearch(keyword, 10, page, includeAccount);
    return [
      for (final item in JsonUtils.list(result['albums']))
        if (JsonUtils.integer(item['id']) > 0) NeteaseAlbumCard.fromJson(item),
    ];
  }

  Future<List<NeteasePlaylist>> searchPlaylists(
    String keyword, {
    int page = 1,
    bool includeAccount = true,
  }) async {
    final result = await _typedSearch(keyword, 1000, page, includeAccount);
    return [
      for (final item in JsonUtils.list(result['playlists']))
        if (JsonUtils.integer(item['id']) > 0) NeteasePlaylist.fromJson(item),
    ];
  }

  /// 云搜索「视频」（MV）分类（`type = 1004`）。
  Future<List<NeteaseMv>> searchMvs(
    String keyword, {
    int page = 1,
    bool includeAccount = true,
  }) async {
    final result = await _typedSearch(keyword, 1004, page, includeAccount);
    return [
      for (final item in JsonUtils.list(result['mvs']))
        if (JsonUtils.integer(item['id']) > 0) NeteaseMv.fromJson(item),
    ];
  }

  // --- Moments (好友动态) ---------------------------------------------------

  /// 关注动态流，`lastTime` 为上一页最后一条动态的时间（毫秒）。
  Future<List<NeteaseEvent>> fetchFollowEvents({
    int lastTime = -1,
    int pageSize = 20,
  }) async {
    final path = NeteaseEndpoints.eventFeedApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {'pagesize': pageSize, 'lasttime': lastTime},
        requireLogin: true,
      ),
      path,
    );
    return _parseEvents(response);
  }

  /// 某个用户的动态列表。
  Future<List<NeteaseEvent>> fetchUserEvents(
    int userId, {
    int lastTime = -1,
    int limit = 30,
  }) async {
    final path = NeteaseEndpoints.userEventsApi(userId);
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'getcounts': true,
          'time': lastTime,
          'limit': limit,
          'total': false,
        },
      ),
      path,
    );
    return _parseEvents(response);
  }

  List<NeteaseEvent> _parseEvents(Map<String, dynamic> response) {
    final raw = JsonUtils.list(response['event']).isNotEmpty
        ? JsonUtils.list(response['event'])
        : JsonUtils.list(response['events']).isNotEmpty
        ? JsonUtils.list(response['events'])
        : JsonUtils.list(response['data']);
    return [
      for (final item in raw)
        if (JsonUtils.integer(item['id'] ?? item['eventId']) > 0)
          NeteaseEvent.fromJson(item),
    ];
  }

  /// 点赞 / 取消点赞资源（歌曲、MV、歌单、动态等，按 threadId 区分）。
  Future<void> likeResource({
    required String threadId,
    required bool like,
    int? cid,
  }) async {
    final path = like
        ? NeteaseEndpoints.resourceLikeApi
        : NeteaseEndpoints.resourceUnlikeApi;
    _client.expectOk(
      await _client.requestEapi(
        path,
        data: {'threadId': threadId, 'cid': ?cid},
        requireLogin: true,
      ),
      path,
    );
  }

  /// 删除自己发布的动态。
  Future<void> deleteEvent(int eventId) async {
    final path = NeteaseEndpoints.eventDeleteApi;
    _client.expectOk(
      await _client.requestEapi(
        path,
        data: {'id': '$eventId'},
        requireLogin: true,
      ),
      path,
    );
  }

  /// 转发动态，[content] 为附带文案（可为空）。
  Future<void> forwardEvent({
    required int eventId,
    required int eventUserId,
    String content = '',
  }) async {
    final path = NeteaseEndpoints.eventForwardApi;
    _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'forwards': content.trim(),
          'id': '$eventId',
          'eventUserId': '$eventUserId',
        },
        requireLogin: true,
      ),
      path,
    );
  }

  /// 将歌曲分享到好友动态，[message] 为附带文案（可为空）。
  Future<void> shareTrackToEvent(MediaTrack track, {String message = ''}) async {
    final path = NeteaseEndpoints.shareFriendsResourceApi;
    _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'type': 'song',
          'msg': message.trim(),
          'id': '${track.songId}',
        },
        requireLogin: true,
      ),
      path,
    );
  }

  // --- MV / video -----------------------------------------------------------

  Future<NeteaseMv> fetchMvDetail(int mvId) async {
    final path = NeteaseEndpoints.mvDetailApi;
    final response = _client.expectOk(
      await _client.requestEapi(path, data: {'id': mvId}),
      path,
    );
    final data = JsonUtils.map(response['data']);
    return NeteaseMv.fromJson(data.isNotEmpty ? data : response);
  }

  /// 解析 MV 播放地址；受版权或地区限制时返回 `null`。
  Future<String?> fetchMvUrl(int mvId, {int r = 1080}) async {
    final path = NeteaseEndpoints.mvUrlApi;
    final response = _client.expectOk(
      await _client.requestEapi(path, data: {'id': mvId, 'r': r}),
      path,
    );
    final data = JsonUtils.map(response['data']);
    final url = JsonUtils.string(data['url'] ?? response['url']);
    return url.isEmpty ? null : url;
  }

  /// 歌手 MV 列表。
  Future<List<NeteaseMv>> fetchArtistMvs(
    int artistId, {
    int limit = 30,
    int offset = 0,
  }) async {
    final path = NeteaseEndpoints.artistMvsApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'artistId': artistId,
          'limit': limit,
          'offset': offset,
          'total': true,
        },
      ),
      path,
    );
    return [
      for (final item in JsonUtils.list(response['mvs']))
        if (JsonUtils.integer(item['id']) > 0) NeteaseMv.fromJson(item),
    ];
  }

  Future<Map<String, dynamic>> _typedSearch(
    String keyword,
    int type,
    int page,
    bool includeAccount,
  ) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.search,
        includeAccount: includeAccount,
        data: {
          's': keyword,
          'type': type,
          'limit': pageSize,
          'offset': (page - 1) * pageSize,
          'total': true,
        },
      ),
      NeteaseEndpoints.search,
    );
    return JsonUtils.map(response['result']);
  }

  // --- Playlists ----------------------------------------------------------

  Future<List<NeteasePlaylist>> fetchUserPlaylists(int userId) async {
    if (!isLoggedIn) return const [];
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.userPlaylist,
        data: {'uid': userId, 'limit': 1000, 'offset': 0, 'includeVideo': true},
        requireLogin: true,
      ),
      NeteaseEndpoints.userPlaylist,
    );
    return [
      for (final item in JsonUtils.list(response['playlist']))
        NeteasePlaylist.fromJson(item),
    ];
  }

  Future<int> createPlaylist(String name) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.playlistCreate,
        data: {'name': name, 'privacy': '0', 'type': 'NORMAL'},
        requireLogin: true,
      ),
      NeteaseEndpoints.playlistCreate,
    );
    final playlist = JsonUtils.map(response['playlist']);
    final createdId = JsonUtils.integer(
      response['id'] ?? response['playlistId'],
    );
    final id = createdId != 0 ? createdId : JsonUtils.integer(playlist['id']);
    if (id <= 0) {
      throw const ApiException(
        code: -1,
        message: '创建歌单失败',
        path: NeteaseEndpoints.playlistCreate,
      );
    }
    return id;
  }

  Future<void> renamePlaylist(int id, String name) async {
    _client.expectOk(
      await _client.request(
        NeteaseEndpoints.playlistNameUpdate,
        data: {'id': id, 'name': name},
        requireLogin: true,
      ),
      NeteaseEndpoints.playlistNameUpdate,
    );
  }

  Future<void> deletePlaylist(int id) async {
    _client.expectOk(
      await _client.request(
        NeteaseEndpoints.playlistDelete,
        data: {
          'ids': jsonEncode([id]),
        },
        requireLogin: true,
      ),
      NeteaseEndpoints.playlistDelete,
    );
  }

  Future<NeteasePlaylist?> fetchPlaylistSummary(int playlistId) async {
    final detail = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.playlistDetail,
        data: {'id': playlistId, 'n': 1, 's': 0},
      ),
      NeteaseEndpoints.playlistDetail,
    );
    final playlist = JsonUtils.map(detail['playlist']);
    return playlist.isEmpty ? null : NeteasePlaylist.fromJson(playlist);
  }

  Future<List<MediaTrack>> fetchPlaylistTracks(int playlistId) async {
    final detail = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.playlistDetail,
        data: {'id': playlistId, 'n': 1000, 's': 8},
      ),
      NeteaseEndpoints.playlistDetail,
    );
    final playlist = JsonUtils.map(detail['playlist']);
    // `trackIds` lists every song in the playlist (including liked playlists
    // well beyond 1000); previously we truncated to 1000, dropping everything
    // past that point. Fetch the full id list, then resolve details in chunks.
    final trackIds = [
      for (final item in JsonUtils.list(playlist['trackIds']))
        JsonUtils.integer(item['id']),
    ].where((id) => id > 0).toList();
    if (trackIds.isEmpty) return const [];

    // /song/detail accepts ~1000 ids per call; chunk to stay safely under it.
    const chunkSize = 800;
    final byId = <int, dynamic>{};
    for (var offset = 0; offset < trackIds.length; offset += chunkSize) {
      final end = (offset + chunkSize).clamp(0, trackIds.length);
      final chunk = trackIds.sublist(offset, end);
      final songs = _client.expectOk(
        await _client.request(
          NeteaseEndpoints.songDetail,
          data: {
            'c': jsonEncode([
              for (final id in chunk) {'id': id},
            ]),
          },
        ),
        NeteaseEndpoints.songDetail,
      );
      for (final song in JsonUtils.list(songs['songs'])) {
        final id = JsonUtils.integer(song['id']);
        if (id > 0) byId[id] = song;
      }
    }
    return [
      for (final id in trackIds)
        if (byId[id] case final song?) _toTrack(song),
    ];
  }

  Future<void> addTracksToPlaylist(int playlistId, List<int> songIds) async {
    if (songIds.isEmpty) return;
    _client.expectOk(
      await _client.request(
        NeteaseEndpoints.playlistTracks,
        data: {
          'op': 'add',
          'pid': playlistId,
          'trackIds': jsonEncode(songIds.map((id) => '$id').toList()),
          'imme': 'true',
        },
        requireLogin: true,
      ),
      NeteaseEndpoints.playlistTracks,
    );
  }

  Future<void> removeTracksFromPlaylist(
    int playlistId,
    List<int> songIds,
  ) async {
    if (songIds.isEmpty) return;
    _client.expectOk(
      await _client.request(
        NeteaseEndpoints.playlistTracks,
        data: {
          'op': 'del',
          'pid': playlistId,
          'trackIds': jsonEncode(songIds.map((id) => '$id').toList()),
          'imme': 'true',
        },
        requireLogin: true,
      ),
      NeteaseEndpoints.playlistTracks,
    );
  }

  Future<void> updateTrackOrder(
    int playlistId,
    List<int> orderedSongIds,
  ) async {
    _client.expectOk(
      await _client.request(
        NeteaseEndpoints.playlistTracks,
        data: {
          'op': 'update',
          'pid': playlistId,
          'trackIds': jsonEncode(orderedSongIds),
          'imme': 'true',
        },
        requireLogin: true,
      ),
      NeteaseEndpoints.playlistTracks,
    );
  }

  // --- Helpers ------------------------------------------------------------

  Future<void> _storeLoginCookie(Map<String, dynamic> response) async {
    final raw = response['cookie'];
    if (raw is String) {
      await _client.cookies.mergeHeader(raw);
    } else if (raw is List) {
      await _client.cookies.mergeHeader(
        raw
            .map((item) => item.toString().split(';').first.trim())
            .where((item) => item.contains('='))
            .join('; '),
      );
    }
  }

  // --- Private messages (私信) ----------------------------------------------

  Future<List<NeteasePrivateSession>> fetchPrivateSessions({
    int limit = 30,
    int offset = 0,
    int currentUserId = 0,
  }) async {
    final path = NeteaseEndpoints.msgPrivateUsers;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {'limit': limit, 'offset': offset, 'total': 'true'},
        requireLogin: true,
      ),
      path,
    );
    return NeteasePrivateSession.listFromResponse(
      response,
      currentUserId: currentUserId,
    );
  }

  /// Returns messages sorted ascending by time (oldest first) for bubble lists.
  Future<List<NeteasePrivateMessage>> fetchPrivateHistory({
    required int userId,
    int limit = 30,
    int before = 0,
  }) async {
    final path = NeteaseEndpoints.msgPrivateHistory;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {
          'userId': '$userId',
          'limit': limit,
          'time': before,
          'total': 'true',
        },
        requireLogin: true,
      ),
      path,
    );
    final body = JsonUtils.map(response['data']).isNotEmpty
        ? JsonUtils.map(response['data'])
        : response;
    final items = [
      for (final item in JsonUtils.list(body['msgs'] ?? body['messages']))
        NeteasePrivateMessage.fromJson(item),
    ]..sort((a, b) => a.time.compareTo(b.time));
    return items;
  }

  Future<NeteasePrivateMessage> sendPrivateText({
    required int targetUserId,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const ApiException(code: -1, message: '私信内容不能为空');
    }
    final path = NeteaseEndpoints.msgPrivateSendApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'type': 'text',
          'msg': trimmed,
          'userIds': '[$targetUserId]',
        },
        requireLogin: true,
      ),
      path,
    );
    final msgId = JsonUtils.string(
      response['msgId'] ?? response['newMsgId'] ?? JsonUtils.map(response['data'])['msgId'],
      fallback: '-${DateTime.now().millisecondsSinceEpoch}',
    );
    return NeteasePrivateMessage(
      id: msgId,
      senderId: 0,
      receiverId: targetUserId,
      time: DateTime.now().millisecondsSinceEpoch,
      text: trimmed,
    );
  }

  Future<NeteasePrivateMessage> sendPrivateSong({
    required int targetUserId,
    required int songId,
    String message = '',
  }) async {
    if (songId <= 0) {
      throw const ApiException(code: -1, message: '歌曲信息无效');
    }
    final path = NeteaseEndpoints.msgPrivateSendApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'type': 'song',
          'id': songId,
          'msg': message.trim(),
          'userIds': '[$targetUserId]',
        },
        requireLogin: true,
      ),
      path,
    );
    return NeteasePrivateMessage(
      id: JsonUtils.string(
        response['msgId'] ?? response['newMsgId'],
        fallback: '-${DateTime.now().millisecondsSinceEpoch}',
      ),
      senderId: 0,
      receiverId: targetUserId,
      time: DateTime.now().millisecondsSinceEpoch,
      text: message.trim(),
      song: NeteaseMessageSong(songId: songId, name: ''),
    );
  }

  // --- Social graph (关注 / 粉丝 / 用户关注关系) -------------------------------

  Future<List<NeteaseUser>> fetchUserFollows({
    required int userId,
    int limit = 30,
    int offset = 0,
  }) async {
    final path = NeteaseEndpoints.userFollows(userId);
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {'offset': offset, 'limit': limit, 'order': true},
        requireLogin: true,
      ),
      path,
    );
    final body = JsonUtils.map(response['data']).isNotEmpty
        ? JsonUtils.map(response['data'])
        : response;
    // The web player returns the *accounts this user is following* under
    // `follow`, while the same key doubles as "do I follow them" in other
    // routes; `follows`/`users` are the older fallbacks. Reading the wrong
    // key silently yields an empty list, so all three are covered.
    return [
      for (final item in JsonUtils.list(
        body['follow'] ?? body['follows'] ?? body['users'],
      ))
        NeteaseUser.fromProfile(item),
    ];
  }

  Future<List<NeteaseUser>> fetchUserFolloweds({
    required int userId,
    int limit = 30,
    int offset = 0,
  }) async {
    final path = NeteaseEndpoints.userFollowedsApi(userId);
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'userId': userId,
          'time': '0',
          'limit': limit,
          'offset': offset,
          'getcounts': 'true',
        },
        requireLogin: true,
      ),
      path,
    );
    final body = JsonUtils.map(response['data']).isNotEmpty
        ? JsonUtils.map(response['data'])
        : response;
    return [
      for (final item in JsonUtils.list(body['followeds'] ?? body['users']))
        NeteaseUser.fromProfile(item),
    ];
  }

  Future<void> followUser(int userId, {required bool follow}) async {
    final path = follow
        ? NeteaseEndpoints.userFollow(userId)
        : NeteaseEndpoints.userUnfollow(userId);
    _client.expectOk(
      await _client.request(path, data: const {}, requireLogin: true),
      path,
    );
  }

  /// Public playlists of a user; unlike [fetchUserPlaylists] it does not force
  /// requiring the local session, so visiting another user's profile works
  /// whenever the upstream endpoint allows guest reads.
  Future<List<NeteasePlaylist>> fetchPublicUserPlaylists(int userId) async {
    final response = _client.expectOk(
      await _client.request(
        NeteaseEndpoints.userPlaylist,
        data: {'uid': userId, 'limit': 1000, 'offset': 0, 'includeVideo': false},
        requireLogin: true,
      ),
      NeteaseEndpoints.userPlaylist,
    );
    return [
      for (final item in JsonUtils.list(response['playlist']))
        NeteasePlaylist.fromJson(item),
    ];
  }

  // --- Album collections (收藏专辑) -------------------------------------------

  Future<void> subscribeAlbum(int albumId, {required bool subscribe}) async {
    final path = subscribe
        ? NeteaseEndpoints.albumSub
        : NeteaseEndpoints.albumUnsub;
    _client.expectOk(
      await _client.request(
        path,
        data: {'id': albumId},
        requireLogin: true,
      ),
      path,
    );
  }

  Future<List<NeteaseAlbumCard>> fetchSubscribedAlbums({
    int limit = 100,
    int offset = 0,
  }) async {
    final path = NeteaseEndpoints.albumSublist;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {'limit': limit, 'offset': offset, 'total': true},
        requireLogin: true,
      ),
      path,
    );
    final data = response['data'];
    final rawList = data is List
        ? data
        : JsonUtils.list(
            JsonUtils.map(data)['list'] ?? response['list'],
          );
    return [
      for (final item in rawList)
        if (item is Map) NeteaseAlbumCard.fromJson(JsonUtils.map(item)),
    ];
  }

  // --- Heart mode & similar artists -------------------------------------------

  Future<List<MediaTrack>> fetchIntelligenceSongs({
    required int songId,
    int playlistId = 0,
    int count = 20,
  }) async {
    final path = NeteaseEndpoints.playmodeIntelligenceApi;
    final response = _client.expectOk(
      await _client.requestEapi(
        path,
        data: {
          'songId': songId,
          'type': 'fromPlayOne',
          'playlistId': playlistId,
          'startMusicId': songId,
          'count': count,
        },
      ),
      path,
    );
    final rawList = JsonUtils.list(
      JsonUtils.map(response['data'])['songs'] ?? response['songs'],
    );
    final tracks = <MediaTrack>[];
    for (final item in rawList) {
      final map = JsonUtils.map(item);
      final songInfo = JsonUtils.map(map['songInfo']);
      final track = _toTrack(songInfo.isNotEmpty ? songInfo : map);
      if (track.songId > 0) tracks.add(track);
    }
    return tracks;
  }

  Future<List<NeteaseArtistCard>> fetchSimilarArtists(
    int artistId, {
    int limit = 20,
  }) async {
    final path = NeteaseEndpoints.simiArtist;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {'artistid': artistId, 'limit': limit},
      ),
      path,
    );
    return [
      for (final item in JsonUtils.list(
        response['artists'] ?? JsonUtils.map(response['data'])['artists'],
      ))
        NeteaseArtistCard.fromJson(item),
    ];
  }

  // --- Comment moderation & floors --------------------------------------------

  Future<void> deleteComment({
    required CommentResourceType type,
    required int resourceId,
    required int commentId,
    String? threadId,
  }) async {
    final path = NeteaseEndpoints.commentDelete;
    _client.expectOk(
      await _client.request(
        path,
        data: {
          'threadId': threadId ?? '${type.threadPrefix}$resourceId',
          'commentId': '$commentId',
        },
        requireLogin: true,
      ),
      path,
    );
  }

  Future<NeteaseCommentFloor> fetchCommentFloor({
    required CommentResourceType type,
    required int resourceId,
    required int parentCommentId,
    int time = -1,
    int limit = 20,
    String? threadId,
  }) async {
    final path = NeteaseEndpoints.commentFloor;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {
          'parentCommentId': '$parentCommentId',
          'threadId': threadId ?? '${type.threadPrefix}$resourceId',
          'time': time,
          'limit': limit,
        },
      ),
      path,
    );
    final body = JsonUtils.map(response['data']).isNotEmpty
        ? JsonUtils.map(response['data'])
        : response;
    return NeteaseCommentFloor(
      comments: [
        for (final item in JsonUtils.list(body['comments']))
          NeteaseComment.fromJson(item),
      ],
      hasMore: JsonUtils.boolean(body['hasMore']),
      cursor: JsonUtils.integer(body['time'] ?? body['cursor'], fallback: -1),
    );
  }

  // --- Notifications (消息通知 / @我) ---------------------------------------

  /// Comment / reply / like notifications for the signed-in account.
  Future<List<NeteaseNotice>> fetchNotices({
    int limit = 30,
    int time = -1,
  }) async {
    final path = NeteaseEndpoints.msgNotices;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {'limit': limit, 'time': time},
        requireLogin: true,
      ),
      path,
    );
    final raw = JsonUtils.list(response['notices']).isNotEmpty
        ? JsonUtils.list(response['notices'])
        : JsonUtils.list(JsonUtils.map(response['data'])['notices']);
    return [for (final item in raw) NeteaseNotice.fromJson(item)];
  }

  /// Mentions of the signed-in account (`@我`).
  Future<List<NeteaseNotice>> fetchMentions({
    int limit = 30,
    int offset = 0,
  }) async {
    final path = NeteaseEndpoints.msgForwards;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {'offset': offset, 'limit': limit, 'total': 'true'},
        requireLogin: true,
      ),
      path,
    );
    final raw = JsonUtils.list(response['forwards']).isNotEmpty
        ? JsonUtils.list(response['forwards'])
        : JsonUtils.list(response['data']);
    return [
      for (final item in raw) NeteaseNotice.fromJson({...item, 'type': 'at'}),
    ];
  }

  // --- Podcast / radio (播客电台) -------------------------------------------

  List<NeteaseRadio> _radiosFrom(Map<String, dynamic> response) {
    for (final key in const ['radios', 'djRadios', 'data', 'hotRadios']) {
      final value = response[key];
      if (value is List) {
        return [
          for (final item in JsonUtils.list(value))
            NeteaseRadio.fromJson(item),
        ];
      }
      if (value is Map) {
        final nested = JsonUtils.map(value);
        for (final innerKey in const ['radios', 'djRadios', 'list', 'data']) {
          final inner = nested[innerKey];
          if (inner is List) {
            return [
              for (final item in JsonUtils.list(inner))
                NeteaseRadio.fromJson(item),
            ];
          }
        }
      }
    }
    return const [];
  }

  Future<List<NeteaseRadioCategory>> fetchDjCategories() async {
    final path = NeteaseEndpoints.djCategories;
    final response = _client.expectOk(await _client.request(path), path);
    var raw = JsonUtils.list(response['categories']);
    if (raw.isEmpty) {
      raw = JsonUtils.list(JsonUtils.map(response['data'])['categories']);
    }
    if (raw.isEmpty) raw = JsonUtils.list(response['data']);
    return [for (final item in raw) NeteaseRadioCategory.fromJson(item)];
  }

  Future<List<NeteaseRadio>> fetchRecommendedRadios() async {
    final path = NeteaseEndpoints.djRecommend;
    final response = _client.expectOk(await _client.request(path), path);
    return _radiosFrom(response);
  }

  Future<List<NeteaseRadio>> fetchHotRadios({
    int limit = 30,
    int offset = 0,
  }) async {
    final path = NeteaseEndpoints.djHot;
    final response = _client.expectOk(
      await _client.request(path, data: {'limit': limit, 'offset': offset}),
      path,
    );
    return _radiosFrom(response);
  }

  Future<List<NeteaseRadio>> fetchCategoryHotRadios({
    required int categoryId,
    int limit = 30,
    int offset = 0,
  }) async {
    final path = NeteaseEndpoints.djCategoryHot;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {'cateId': categoryId, 'limit': limit, 'offset': offset},
      ),
      path,
    );
    return _radiosFrom(response);
  }

  Future<NeteaseRadio> fetchRadioDetail(int radioId) async {
    final path = NeteaseEndpoints.djDetail;
    final response = _client.expectOk(
      await _client.request(path, data: {'id': radioId}),
      path,
    );
    final data = JsonUtils.map(response['data']);
    final nestedRadio = JsonUtils.map(data['radio']);
    final body = data.isNotEmpty
        ? (nestedRadio.isNotEmpty ? nestedRadio : data)
        : response;
    return NeteaseRadio.fromJson(body);
  }

  Future<List<NeteaseDjProgram>> fetchRadioPrograms({
    required int radioId,
    int limit = 30,
    int offset = 0,
  }) async {
    final path = NeteaseEndpoints.djPrograms;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {
          'radioId': radioId,
          'limit': limit,
          'offset': offset,
          'asc': false,
        },
      ),
      path,
    );
    return [
      for (final item in JsonUtils.list(response['programs']))
        NeteaseDjProgram.fromJson(item),
    ];
  }

  Future<List<NeteaseRadio>> fetchSubscribedRadios({
    int limit = 50,
    int offset = 0,
  }) async {
    final path = NeteaseEndpoints.djSublist;
    final response = _client.expectOk(
      await _client.request(
        path,
        data: {'limit': limit, 'offset': offset, 'total': true},
        requireLogin: true,
      ),
      path,
    );
    return _radiosFrom(response);
  }

  Future<void> subscribeRadio(int radioId, {required bool subscribe}) async {
    final path = subscribe ? NeteaseEndpoints.djSub : NeteaseEndpoints.djUnsub;
    _client.expectOk(
      await _client.request(path, data: {'id': radioId}, requireLogin: true),
      path,
    );
  }

  MediaTrack _toTrack(Map<String, dynamic> song) {
    final artists = JsonUtils.list(song['ar']).isNotEmpty
        ? JsonUtils.list(song['ar'])
        : JsonUtils.list(song['artists']);
    final album = JsonUtils.map(song['al']).isNotEmpty
        ? JsonUtils.map(song['al'])
        : JsonUtils.map(song['album']);
    final durationMillis = JsonUtils.integer(song['dt']);
    final legacyDuration = JsonUtils.integer(song['duration']);
    final duration = durationMillis > 0
        ? Duration(milliseconds: durationMillis)
        : (legacyDuration > 0
              ? Duration(milliseconds: legacyDuration)
              : Duration.zero);

    return MediaTrack(
      songId: JsonUtils.integer(song['id']),
      title: JsonUtils.string(song['name'], fallback: '未知歌曲'),
      artist: artists.isEmpty
          ? '未知歌手'
          : artists
                .map((artist) => JsonUtils.string(artist['name']))
                .join(' / '),
      cover: JsonUtils.string(album['picUrl'] ?? song['picUrl']),
      duration: duration,
      artistId: artists.isEmpty ? 0 : JsonUtils.integer(artists.first['id']),
      albumId: JsonUtils.integer(album['id']),
      albumName: JsonUtils.string(album['name']),
      vip: JsonUtils.integer(song['fee']) == 1,
    );
  }
}
