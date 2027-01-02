import 'package:flowingpod/core/models/json_utils.dart';

String _idText(Object? value) {
  if (value == null) return '';
  if (value is String) return value.trim();
  if (value is num) return value.toInt().toString();
  return '$value';
}

int _intValue(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

/// 一起听房间成员。
class ListenTogetherUser {
  const ListenTogetherUser({
    required this.userId,
    this.nickname = '网易云用户',
    this.avatarUrl = '',
  });

  final String userId;
  final String nickname;
  final String avatarUrl;

  factory ListenTogetherUser.fromJson(Map<String, dynamic> json) =>
      ListenTogetherUser(
        userId: _idText(json['userId'] ?? json['id']),
        nickname: JsonUtils.string(json['nickname'], fallback: '网易云用户'),
        avatarUrl: JsonUtils.string(json['avatarUrl']),
      );
}

/// 一起听房间信息（`roomInfo`）。
class ListenTogetherRoom {
  const ListenTogetherRoom({
    required this.roomId,
    this.creatorId = '',
    this.users = const [],
    this.roomCreateTime = 0,
  });

  final String roomId;
  final String creatorId;
  final List<ListenTogetherUser> users;
  final int roomCreateTime;

  bool isCreator(String userId) =>
      creatorId.isNotEmpty && userId.isNotEmpty && creatorId == userId;

  factory ListenTogetherRoom.fromJson(Map<String, dynamic> json) =>
      ListenTogetherRoom(
        roomId: _idText(json['roomId'] ?? json['id']),
        creatorId: _idText(
          json['creatorId'] ??
              json['creatorUid'] ??
              json['creatorUserId'] ??
              json['creatorUserIdStr'],
        ),
        users: [
          for (final item in JsonUtils.list(json['roomUsers'] ?? json['users']))
            ListenTogetherUser.fromJson(item),
        ],
        roomCreateTime: _intValue(
          json['roomCreateTime'] ?? json['createTime'],
        ),
      );
}

/// 一起听状态（`/listen/together/status/get`）。
class ListenTogetherStatus {
  const ListenTogetherStatus({
    this.inRoom = false,
    this.room,
    this.status = '',
  });

  final bool inRoom;
  final ListenTogetherRoom? room;
  final String status;

  factory ListenTogetherStatus.fromJson(Map<String, dynamic> json) {
    final data = JsonUtils.map(json['data']).isNotEmpty
        ? JsonUtils.map(json['data'])
        : json;
    final roomInfo = JsonUtils.map(data['roomInfo']);
    final room = roomInfo.isNotEmpty
        ? ListenTogetherRoom.fromJson(roomInfo)
        : null;
    return ListenTogetherStatus(
      inRoom:
          JsonUtils.boolean(data['inRoom'] ?? data['isInRoom']) &&
          room != null &&
          room.roomId.isNotEmpty,
      room: room,
      status: JsonUtils.string(data['status']),
    );
  }
}

/// 创建 / 接受邀请接口返回的房间载荷。
class ListenTogetherRoomPayload {
  const ListenTogetherRoomPayload({
    this.room,
    this.type = '',
    this.hintText = '',
  });

  final ListenTogetherRoom? room;
  final String type;
  final String hintText;

  factory ListenTogetherRoomPayload.fromJson(Map<String, dynamic> json) {
    final data = JsonUtils.map(json['data']).isNotEmpty
        ? JsonUtils.map(json['data'])
        : json;
    final roomInfo = JsonUtils.map(data['roomInfo']);
    return ListenTogetherRoomPayload(
      room: roomInfo.isNotEmpty ? ListenTogetherRoom.fromJson(roomInfo) : null,
      type: JsonUtils.string(data['type']),
      hintText: JsonUtils.string(data['hintText']),
    );
  }
}

/// 房间可加入检查结果（`/api/listen/together/room/check`）。
class ListenTogetherRoomCheck {
  const ListenTogetherRoomCheck({
    this.joinable = false,
    this.status = '',
    this.type = '',
  });

  final bool joinable;
  final String status;
  final String type;

  factory ListenTogetherRoomCheck.fromJson(Map<String, dynamic> json) {
    final data = JsonUtils.map(json['data']).isNotEmpty
        ? JsonUtils.map(json['data'])
        : json;
    return ListenTogetherRoomCheck(
      joinable: JsonUtils.boolean(data['joinable']),
      status: JsonUtils.string(data['status']),
      type: JsonUtils.string(data['type']),
    );
  }
}

/// 房间播放指令（`playCommand`）。
class ListenTogetherPlayCommand {
  const ListenTogetherPlayCommand({
    this.userId = '',
    this.commandType = '',
    this.formerSongId = '',
    this.targetSongId = '',
    this.progressMs = 0,
    this.playStatus = '',
    this.clientSeq = 0,
    this.serverSeq = 0,
  });

  final String userId;
  final String commandType;
  final String formerSongId;
  final String targetSongId;
  final int progressMs;
  final String playStatus;
  final int clientSeq;
  final int serverSeq;

  int? get targetSongNumericId {
    final id = int.tryParse(targetSongId);
    return id != null && id > 0 ? id : null;
  }

  /// 指令隐含的播放 / 暂停意图；未指明时为 `null`。
  bool? get shouldPlay {
    switch (playStatus.toUpperCase()) {
      case 'PLAY':
      case 'PLAYING':
        return true;
      case 'PAUSE':
      case 'PAUSED':
        return false;
      default:
        return switch (commandType.toUpperCase()) {
          'PLAY' || 'GOTO' || 'NEXT' || 'PREV' => true,
          'PAUSE' => false,
          _ => null,
        };
    }
  }

  factory ListenTogetherPlayCommand.fromJson(Map<String, dynamic> json) =>
      ListenTogetherPlayCommand(
        userId: _idText(json['userId']),
        commandType: JsonUtils.string(json['commandType']),
        formerSongId: _idText(json['formerSongId']),
        targetSongId: _idText(json['targetSongId']),
        progressMs: _intValue(json['progress']),
        playStatus: JsonUtils.string(json['playStatus']),
        clientSeq: _intValue(json['clientSeq']),
        serverSeq: _intValue(json['serverSeq']),
      );
}

class ListenTogetherPlaylistVersion {
  const ListenTogetherPlaylistVersion({required this.userId, this.version = 0});

  final String userId;
  final int version;

  factory ListenTogetherPlaylistVersion.fromJson(Map<String, dynamic> json) =>
      ListenTogetherPlaylistVersion(
        userId: _idText(json['userId']),
        version: _intValue(json['version']),
      );
}

/// 房间播放列表快照（`playlist`）。
class ListenTogetherPlaylistSnapshot {
  const ListenTogetherPlaylistSnapshot({
    this.displaySongIds = const [],
    this.randomSongIds = const [],
    this.playMode = '',
    this.replace = false,
    this.versions = const [],
  });

  final List<int> displaySongIds;
  final List<int> randomSongIds;
  final String playMode;
  final bool replace;
  final List<ListenTogetherPlaylistVersion> versions;

  bool get isRandomMode {
    final mode = playMode.toUpperCase();
    return mode.contains('RANDOM') || mode.contains('SHUFFLE');
  }

  /// 当前实际播放顺序：随机模式下优先使用随机列表。
  List<int> get playbackSongIds {
    if (isRandomMode && randomSongIds.isNotEmpty) return randomSongIds;
    return displaySongIds;
  }

  factory ListenTogetherPlaylistSnapshot.fromJson(Map<String, dynamic> json) {
    List<int> parseIds(Object? raw) {
      Object? source = raw;
      if (raw is Map) {
        final map = JsonUtils.map(raw);
        source = map['result'] ?? map['songIds'] ?? map['ids'];
      }
      if (source is! List) return const [];
      final ids = <int>[];
      for (final item in source) {
        final id = item is Map
            ? _intValue(item['id'] ?? item['songId'])
            : _intValue(item);
        if (id > 0 && !ids.contains(id)) ids.add(id);
      }
      return ids;
    }

    return ListenTogetherPlaylistSnapshot(
      displaySongIds: parseIds(json['displayList']),
      randomSongIds: parseIds(json['randomList']),
      playMode: JsonUtils.string(json['playMode']),
      replace: JsonUtils.boolean(json['replace']),
      versions: [
        for (final item in JsonUtils.list(json['version']))
          ListenTogetherPlaylistVersion.fromJson(item),
      ],
    );
  }
}

/// 房间播放状态（`/api/listen/together/sync/playlist/get`）。
class ListenTogetherPlayback {
  const ListenTogetherPlayback({this.playlist, this.playCommand});

  final ListenTogetherPlaylistSnapshot? playlist;
  final ListenTogetherPlayCommand? playCommand;

  factory ListenTogetherPlayback.fromJson(Map<String, dynamic> json) {
    final data = JsonUtils.map(json['data']).isNotEmpty
        ? JsonUtils.map(json['data'])
        : json;
    final playlistJson = JsonUtils.map(data['playlist']);
    final commandJson = JsonUtils.map(data['playCommand']);
    return ListenTogetherPlayback(
      playlist: playlistJson.isNotEmpty
          ? ListenTogetherPlaylistSnapshot.fromJson(playlistJson)
          : null,
      playCommand: commandJson.isNotEmpty
          ? ListenTogetherPlayCommand.fromJson(commandJson)
          : null,
    );
  }
}

/// 一起听邀请信息：支持分享链接与 `roomId:inviterId` 两种格式。
class ListenTogetherInvitation {
  const ListenTogetherInvitation({
    required this.roomId,
    required this.inviterId,
  });

  final String roomId;
  final String inviterId;

  String get shareUrl =>
      'https://st.music.163.com/listen-together/share/'
      '?roomId=$roomId&inviterId=$inviterId';

  static ListenTogetherInvitation? tryParse(String input) {
    final text = input.trim();
    if (text.isEmpty) return null;
    final normalized = text.replaceAll('&amp;', '&');
    final tokens = normalized.split(RegExp(r'\s+'));
    final candidate = tokens.firstWhere(
      (token) => token.toLowerCase().contains('roomid='),
      orElse: () => normalized,
    );
    final raw = candidate.contains('://')
        ? candidate
        : 'https://st.music.163.com/listen-together/share/?$candidate';
    final uri = Uri.tryParse(raw);
    if (uri != null) {
      String? pick(List<String> keys) {
        for (final key in keys) {
          final value = uri.queryParameters[key]?.trim();
          if (value != null && value.isNotEmpty) return value;
        }
        return null;
      }

      final roomId = pick(['roomId', 'room_id', 'rid']);
      final inviterId = pick([
        'inviterId',
        'inviter_id',
        'inviterUid',
        'inviter_uid',
        'creatorId',
        'creator_id',
        'userId',
      ]);
      if (roomId != null && inviterId != null) {
        return ListenTogetherInvitation(roomId: roomId, inviterId: inviterId);
      }
    }
    final match = RegExp(r'^([0-9a-zA-Z_]+):(\d+)$').firstMatch(text);
    if (match != null) {
      return ListenTogetherInvitation(
        roomId: match.group(1)!,
        inviterId: match.group(2)!,
      );
    }
    return null;
  }
}
