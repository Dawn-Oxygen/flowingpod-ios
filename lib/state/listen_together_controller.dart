import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/listen_together.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/data/repositories/netease_repository.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const Object _unset = Object();

/// 一起听页面状态。
class ListenTogetherState {
  const ListenTogetherState({
    this.loading = false,
    this.busy = false,
    this.room,
    this.roomPlaylist = const [],
    this.error,
    this.lastCommandSeq = 0,
    this.lastCommandType = '',
  });

  final bool loading;
  final bool busy;
  final ListenTogetherRoom? room;
  final List<MediaTrack> roomPlaylist;
  final String? error;
  final int lastCommandSeq;
  final String lastCommandType;

  bool get inRoom => room != null && room!.roomId.isNotEmpty;

  ListenTogetherState copyWith({
    bool? loading,
    bool? busy,
    ListenTogetherRoom? room,
    List<MediaTrack>? roomPlaylist,
    Object? error = _unset,
    int? lastCommandSeq,
    String? lastCommandType,
  }) => ListenTogetherState(
    loading: loading ?? this.loading,
    busy: busy ?? this.busy,
    room: room ?? this.room,
    roomPlaylist: roomPlaylist ?? this.roomPlaylist,
    error: identical(error, _unset) ? this.error : error as String?,
    lastCommandSeq: lastCommandSeq ?? this.lastCommandSeq,
    lastCommandType: lastCommandType ?? this.lastCommandType,
  );
}

/// 一起听房间控制器：通过官方 HTTP 协议创建 / 加入房间、轮询播放状态并同步本地播放。
final NotifierProvider<ListenTogetherController, ListenTogetherState>
listenTogetherProvider =
    NotifierProvider<ListenTogetherController, ListenTogetherState>(
      ListenTogetherController.new,
    );

class ListenTogetherController extends Notifier<ListenTogetherState> {
  final Map<int, MediaTrack> _trackCache = {};
  int _clientSeq = 0;
  int _playlistVersion = 0;
  int _appliedServerSeq = 0;

  @override
  ListenTogetherState build() => const ListenTogetherState();

  bool get _loggedIn => ref.read(neteaseAuthProvider).isLoggedIn;
  int get _myUserId => ref.read(neteaseAuthProvider).user?.userId ?? 0;
  NeteaseRepository get _repo => ref.read(neteaseRepositoryProvider);

  /// 查询当前账号是否已在房间，并在房间内时拉取一次房间状态。
  Future<void> loadStatus() async {
    if (!_loggedIn) {
      state = const ListenTogetherState();
      return;
    }
    state = state.copyWith(loading: true, error: null);
    try {
      final status = await _repo.fetchListenTogetherStatus();
      if (!ref.mounted) return;
      if (status.inRoom && status.room != null) {
        _resetRoom();
        state = ListenTogetherState(room: status.room);
        await syncPlayback();
      } else {
        state = const ListenTogetherState();
      }
    } on ApiException catch (error) {
      if (!ref.mounted) return;
      state = ListenTogetherState(error: error.message);
    } catch (_) {
      if (!ref.mounted) return;
      state = const ListenTogetherState(error: '一起听状态加载失败');
    }
  }

  Future<bool> createRoom() async {
    if (state.busy) return false;
    state = state.copyWith(busy: true, error: null);
    try {
      final payload = await _repo.createListenTogetherRoom();
      if (!ref.mounted) return false;
      _resetRoom();
      state = ListenTogetherState(room: payload.room);
      await syncPlayback();
      return true;
    } on ApiException catch (error) {
      if (ref.mounted) {
        state = const ListenTogetherState().copyWith(error: error.message);
      }
      return false;
    } catch (_) {
      if (ref.mounted) {
        state = const ListenTogetherState().copyWith(error: '创建一起听房间失败');
      }
      return false;
    }
  }

  Future<bool> join(String input) async {
    if (state.busy) return false;
    final invitation = ListenTogetherInvitation.tryParse(input);
    if (invitation == null) {
      state = state.copyWith(error: '邀请链接无效，请粘贴完整的一起听邀请链接');
      return false;
    }
    state = state.copyWith(busy: true, error: null);
    try {
      final payload = await _repo.acceptListenTogetherInvitation(
        roomId: invitation.roomId,
        inviterId: invitation.inviterId,
      );
      if (!ref.mounted) return false;
      _resetRoom();
      state = ListenTogetherState(room: payload.room);
      await syncPlayback();
      return true;
    } on ApiException catch (error) {
      if (ref.mounted) {
        state = state.copyWith(busy: false, error: error.message);
      }
      return false;
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(busy: false, error: '加入一起听房间失败');
      }
      return false;
    }
  }

  Future<void> leave() async {
    final room = state.room;
    if (room == null || state.busy) return;
    state = state.copyWith(busy: true, error: null);
    try {
      await _repo.endListenTogetherRoom(room.roomId);
      if (!ref.mounted) return;
      _resetRoom();
      state = const ListenTogetherState();
    } on ApiException catch (error) {
      if (ref.mounted) state = state.copyWith(busy: false, error: error.message);
    } catch (_) {
      if (ref.mounted) state = state.copyWith(busy: false, error: '结束一起听失败');
    }
  }

  void _resetRoom() {
    _trackCache.clear();
    _appliedServerSeq = 0;
  }

  /// 拉取房间歌单与最新播放指令，并把他人指令应用到本地播放器。
  Future<void> syncPlayback() async {
    final room = state.room;
    if (room == null) return;
    try {
      final playback = await _repo.fetchListenTogetherPlayback(room.roomId);
      if (!ref.mounted) return;
      final playlist = playback.playlist;
      if (playlist != null) {
        final tracks = await _ensureTracks(playlist.playbackSongIds);
        if (!ref.mounted) return;
        state = state.copyWith(roomPlaylist: tracks);
      }
      final command = playback.playCommand;
      if (command != null && command.serverSeq > _appliedServerSeq) {
        _appliedServerSeq = command.serverSeq;
        state = state.copyWith(
          lastCommandSeq: command.serverSeq,
          lastCommandType: command.commandType,
        );
        if (command.userId.isEmpty || command.userId != '$_myUserId') {
          await _applyCommand(command);
        }
      }
    } catch (_) {
      // 轮询失败静默，下一轮重试。
    }
  }

  Future<List<MediaTrack>> _ensureTracks(List<int> ids) async {
    final missing = [
      for (final id in ids)
        if (!_trackCache.containsKey(id)) id,
    ];
    if (missing.isNotEmpty) {
      final fetched = await _repo.fetchSongDetails(missing);
      for (final track in fetched) {
        _trackCache[track.songId] = track;
      }
    }
    return [
      for (final id in ids) ?_trackCache[id],
    ];
  }

  Future<void> _applyCommand(ListenTogetherPlayCommand command) async {
    final player = ref.read(playerStateProvider.notifier);
    final current = ref.read(playerStateProvider).currentTrack;
    final targetId = command.targetSongNumericId;
    final type = command.commandType.toUpperCase();
    final shouldPlay = command.shouldPlay;
    final switchTrack =
        targetId != null &&
        (type == 'GOTO' ||
            type == 'NEXT' ||
            type == 'PREV' ||
            ((type == 'PLAY' || type.isEmpty) && current?.songId != targetId));
    if (switchTrack) {
      var tracks = state.roomPlaylist;
      var index = tracks.indexWhere((track) => track.songId == targetId);
      if (index < 0) {
        final fetched = await _ensureTracks([targetId]);
        if (fetched.isNotEmpty) {
          tracks = fetched;
          index = 0;
        }
      }
      if (index >= 0 && tracks.isNotEmpty) {
        await player.playTracks(tracks, startIndex: index);
      }
    }
    if (command.progressMs > 0) {
      await player.seek(Duration(milliseconds: command.progressMs));
    }
    if (shouldPlay == true) {
      await player.play();
    } else if (shouldPlay == false) {
      await player.pause();
    }
  }

  /// 发送心跳，让房间内其他人看到当前歌曲与进度。
  Future<void> sendHeartbeat() async {
    final room = state.room;
    if (room == null) return;
    final playerState = ref.read(playerStateProvider);
    final track = playerState.currentTrack;
    if (track == null || track.songId <= 0) return;
    final position = ref.read(playbackPositionProvider).value ?? Duration.zero;
    try {
      await _repo.sendListenTogetherHeartbeat(
        roomId: room.roomId,
        songId: track.songId,
        playing: playerState.playing,
        progress: position,
      );
    } catch (_) {
      // 心跳失败不影响页面。
    }
  }

  /// 手动把当前播放状态上报到房间；[commandType] 缺省按播放 / 暂停推断。
  Future<bool> reportCurrentState({String? commandType}) async {
    final room = state.room;
    if (room == null) return false;
    final playerState = ref.read(playerStateProvider);
    final track = playerState.currentTrack;
    if (track == null || track.songId <= 0) {
      state = state.copyWith(error: '当前没有可同步的播放歌曲');
      return false;
    }
    final position = ref.read(playbackPositionProvider).value ?? Duration.zero;
    final type = commandType ?? (playerState.playing ? 'PLAY' : 'PAUSE');
    try {
      await _repo.reportListenTogetherCommand(
        roomId: room.roomId,
        commandType: type,
        targetSongId: track.songId,
        progressMs: position.inMilliseconds,
        playing: playerState.playing,
        clientSeq: ++_clientSeq,
      );
      if (ref.mounted) state = state.copyWith(error: null);
      return true;
    } on ApiException catch (error) {
      if (ref.mounted) state = state.copyWith(error: error.message);
      return false;
    } catch (_) {
      if (ref.mounted) state = state.copyWith(error: '同步播放状态失败');
      return false;
    }
  }

  /// 把当前播放队列同步为房间播放列表。
  Future<bool> reportCurrentQueue() async {
    final room = state.room;
    if (room == null) return false;
    final queue = ref
        .read(playerStateProvider)
        .queue
        .where((track) => track.songId > 0)
        .toList();
    if (queue.isEmpty) {
      state = state.copyWith(error: '当前播放队列为空，无法同步歌单');
      return false;
    }
    try {
      await _repo.reportListenTogetherPlaylist(
        roomId: room.roomId,
        userId: _myUserId,
        version: ++_playlistVersion,
        songIds: [for (final track in queue) track.songId],
      );
      if (!ref.mounted) return false;
      state = state.copyWith(roomPlaylist: queue, error: null);
      return true;
    } on ApiException catch (error) {
      if (ref.mounted) state = state.copyWith(error: error.message);
      return false;
    } catch (_) {
      if (ref.mounted) state = state.copyWith(error: '同步歌单失败');
      return false;
    }
  }
}
