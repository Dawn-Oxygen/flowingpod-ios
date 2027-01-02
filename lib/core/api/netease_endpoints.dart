/// Paths of the NetEase web API used through `NeteaseClient`'s `weapi`
/// encryption.
abstract final class NeteaseEndpoints {
  /// Host serving the `weapi` routes.
  static const String host = 'https://music.163.com';

  /// Host serving the `eapi` routes (`requestEapi` takes `/api/...` paths).
  static const String eapiHost = 'https://interface.music.163.com';

  // --- Account / authentication -------------------------------------------
  static const String account = '/nuser/account/get';
  static const String logout = '/logout';

  /// QR login: request a key, render the URL, then poll the check endpoint.
  static const String qrKey = '/login/qrcode/unikey';
  static const String qrCheck = '/login/qrcode/client/login';

  // --- Phone (SMS) login --------------------------------------------------
  static const String smsSend = '/sms/captcha/sent';
  static const String smsLogin = '/w/login/cellphone';

  // --- Search -------------------------------------------------------------
  static const String search = '/cloudsearch/pc';
  static const String searchSuggest = '/search/suggest/web';

  /// 默认搜索关键词（eapi）。
  static const String searchDefaultApi = '/api/search/defaultkeyword/get';

  // --- Songs --------------------------------------------------------------
  /// Player URL endpoint selected by a named `level` instead of a bitrate.
  ///
  /// eapi route (`/api/...` on `interface.music.163.com`). NetEase answers
  /// this client channel with risk-control (`code: -460` / `-2`) for many
  /// accounts, so [songUrlV1Web] is tried first; this route is the fallback
  /// and the one guest tokens can use.
  static const String songUrlV1 = '/api/song/enhance/player/url/v1';

  /// Web (weapi) twin of [songUrlV1].
  ///
  /// The web client channel does not carry the device fingerprint that trips
  /// the eapi risk-control, so it keeps returning stream URLs for signed-in
  /// sessions (see the community fix in AlgerMusicPlayer#801 / kumone#236).
  static const String songUrlV1Web = '/song/enhance/player/url/v1';

  /// Legacy weapi player URL route selected by bitrate (`br`), last resort.
  static const String songUrlLegacy = '/song/enhance/player/url';
  static const String songDetail = '/v3/song/detail';
  static const String like = '/radio/like';

  /// Timed lyrics (`lrc`) and their translation (`tlyric`).
  static const String lyric = '/song/lyric';

  /// 新版歌词接口，响应额外包含 `yrc`（逐字歌词）。
  static const String lyricNew = '/song/lyric/v1';

  // --- Personal FM (私人漫游) ---------------------------------------------
  /// Returns a small batch of songs picked for the signed-in account.
  static const String personalFm = '/v1/radio/get';

  // --- Discovery (每日推荐 / 推荐歌单 / 榜单) -------------------------------
  static const String recommendResource = '/v1/discovery/recommend/resource';
  static const String dailyRecommendSongs = '/v3/discovery/recommend/songs';
  static const String personalizedPlaylists = '/personalized';
  static const String toplistDetail = '/toplist/detail';

  /// 歌单广场：分类列表与按分类分页的歌单。
  static const String playlistCatlist = '/playlist/catlist';

  /// 歌单广场按分类分页（eapi，新路由；旧的 `/top/playlist` weapi 已下线）。
  static const String playlistListApi = '/api/playlist/list';

  /// 新歌速递与新碟上架。
  static const String newSongs = '/personalized/newsong';
  static const String newAlbums = '/top/album';

  // --- Artists & albums ---------------------------------------------------
  static const String artistDetail = '/v1/artist';
  static const String artistAlbums = '/artist/album';
  static const String artistSongs = '/artist/songs';
  static const String albumDetail = '/v1/album';

  // --- Comments -----------------------------------------------------------
  static const String resourceComments = '/resource/comments';

  /// v1 评论按资源 threadId 区分（如 `R_SO_4_123`、`A_PL_0_123`）。
  static String resourceCommentsThread(String threadId) =>
      '/v1/resource/comments/$threadId';

  static const String commentLike = '/v1/comment/like';
  static const String commentUnlike = '/v1/comment/unlike';
  static const String commentAdd = '/resource/comments/add';
  static const String commentReply = '/resource/comments/reply';

  // --- User profile & listening record ------------------------------------
  static const String userRecord = '/v1/play/record';
  static String userDetail(int userId) => '/v1/user/detail/$userId';

  // --- Open-source inspired extras ----------------------------------------

  static const String simiSong = '/v1/discovery/simiSong';
  static const String hotSearchDetail = '/hotsearchlist/get';
  static const String userCloud = '/v1/cloud/get';
  static const String fmTrash = '/radio/trash/add';
  static const String playlistSubscribe = '/playlist/subscribe';
  static const String playlistUnsubscribe = '/playlist/unsubscribe';
  static const String artistSub = '/artist/sub';
  static const String artistUnsub = '/artist/unsub';
  static const String artistSublist = '/artist/sublist';

  // --- Playlists ----------------------------------------------------------
  static const String userPlaylist = '/user/playlist';
  static const String playlistCreate = '/playlist/create';
  static const String playlistNameUpdate = '/playlist/name/update';
  static const String playlistDelete = '/playlist/remove';
  static const String playlistTracks = '/playlist/manipulate/tracks';
  static const String playlistDetail = '/v6/playlist/detail';

  // --- Private messages (私信) ---------------------------------------------
  static const String msgPrivateUsers = '/msg/private/users';
  static const String msgPrivateHistory = '/msg/private/history';
  static const String msgPrivateSendApi = '/api/msg/private/send';

  // --- Social graph & user profiles ----------------------------------------
  static String userFollows(int userId) => '/user/getfollows/$userId';
  static String userFollowedsApi(int userId) =>
      '/api/user/getfolloweds/$userId';
  static String userFollow(int userId) => '/user/follow/$userId';
  static String userUnfollow(int userId) => '/user/delfollow/$userId';

  // --- Album collections ----------------------------------------------------
  static const String albumSub = '/album/sub';
  static const String albumUnsub = '/album/unsub';
  static const String albumSublist = '/album/sublist';

  // --- Heart mode & similar artists -----------------------------------------
  static const String playmodeIntelligenceApi =
      '/api/playmode/intelligence/list';
  static const String simiArtist = '/discovery/simiArtist';

  // --- Password / cookie login ---------------------------------------------
  /// Email / account + password login (eapi, `md5(password)` in `password`).
  static const String passwordLoginApi = '/api/w/login';

  // --- Notifications (消息通知 / @我) ---------------------------------------
  static const String msgNotices = '/msg/notices';
  static const String msgForwards = '/forwards/get';

  // --- Podcast / radio (播客电台) -------------------------------------------
  static const String djCategories = '/djradio/category/get';
  static const String djHot = '/djradio/hot/v1';
  static const String djCategoryHot = '/djradio/hot';
  static const String djRecommend = '/djradio/recommend/v1';
  static const String djDetail = '/djradio/v2/get';
  static const String djPrograms = '/dj/program/byradio';
  static const String djProgramDetail = '/dj/program/detail';
  static const String djSub = '/djradio/sub';
  static const String djUnsub = '/djradio/unsub';
  static const String djSublist = '/djradio/get/subed';

  // --- Comment management & floor -------------------------------------------
  static const String commentDelete = '/resource/comments/delete';
  static const String commentFloor = '/resource/comment/floor/get';
  static const String commentNewApi = '/api/v2/resource/comments';

  // --- Moments / events (好友动态) -------------------------------------------
  static const String eventFeedApi = '/api/v1/event/get';
  static String userEventsApi(int userId) => '/api/event/get/$userId';
  static const String eventDeleteApi = '/api/event/delete';
  static const String eventForwardApi = '/api/event/forward';
  static const String shareFriendsResourceApi = '/api/share/friends/resource';
  static const String resourceLikeApi = '/api/resource/like';
  static const String resourceUnlikeApi = '/api/resource/unlike';

  // --- MV / video -----------------------------------------------------------
  static const String mvDetailApi = '/api/v1/mv/detail';
  static const String mvUrlApi = '/api/song/enhance/play/mv/url';
  static const String artistMvsApi = '/api/artist/mvs';

  // --- Listen together (一起听) ----------------------------------------------
  static const String listenTogetherCreateApi =
      '/api/listen/together/room/create';
  static const String listenTogetherCheckApi =
      '/api/listen/together/room/check';
  static const String listenTogetherAcceptApi =
      '/api/listen/together/play/invitation/accept';
  static const String listenTogetherEndApi = '/api/listen/together/end/v2';
  static const String listenTogetherStatus = '/listen/together/status/get';
  static const String listenTogetherHeartbeatApi =
      '/api/listen/together/heartbeat';
  static const String listenTogetherPlayCommandApi =
      '/api/listen/together/play/command/report';
  static const String listenTogetherSyncPlaylistApi =
      '/api/listen/together/sync/playlist/get';
  static const String listenTogetherSyncListCommandApi =
      '/api/listen/together/sync/list/command/report';

  /// 动态图片上传与登记（NOS `yyimgs` 桶）。
  static const String eventImageToken = '/nos/token/alloc';
  static const String eventImageRegister = '/upload/event/img/v1';
  static const String eventImageUploadHost = 'https://nosup-hz1.127.net';
  static const String eventShareApi = '/share/friends/resource';
  static const String eventShareEapi = '/api/share/friends/resource';

  // --- Cloud drive ----------------------------------------------------------
  static const String cloudDeleteApi = '/api/cloud/del';

  /// 云盘上传：检查文件、分配 NOS 令牌、提交信息、发布与匹配。
  static const String cloudUploadCheckApi = '/api/cloud/upload/check';
  static const String cloudUploadToken = '/nos/token/alloc';
  static const String cloudUploadInfoApi = '/api/upload/cloud/info/v2';
  static const String cloudPubApi = '/api/cloud/pub/v2';
  static const String cloudMatch = '/cloud/user/song/match';

  /// 云盘音频文件存放的 NOS bucket 与上传入口。
  static const String cloudBucket = 'jd-musicrep-privatecloud-audio-public';
  static const String cloudNosUploadHost = 'http://45.127.129.8';
}
