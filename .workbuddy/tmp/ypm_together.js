import request from '@/utils/request';

/**
 * 网易云音乐「一起听」接口封装
 *
 * 说明：这些接口对应网易官方客户端使用的 /api/listen/together/* 系列接口。
 * 房间的实时播放指令推送在官方客户端中通过网易云信(NIM)聊天室完成，
 * 该通道需要原生层凭证，此处仅实现官方 HTTP 协议部分：
 *  - 房间生命周期：创建 / 检查 / 接受邀请 / 结束
 *  - 状态同步：获取状态（成员列表）
 *  - 心跳：按歌曲上报播放进度
 *  - 播放指令：播放 / 暂停 / 切歌 / 拖动进度
 *  - 播放列表：获取房间列表 / 上报列表变更
 */

/**
 * 创建一起听房间
 */
export function listenTogetherRoomCreate() {
  return request({
    url: '/listentogether/room/create',
    method: 'get',
    params: {
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 检查房间情况
 * @param {Object} params
 * @param {string} params.roomId 房间 ID
 */
export function listenTogetherRoomCheck(params) {
  return request({
    url: '/listentogether/room/check',
    method: 'get',
    params: {
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 接受一起听邀请 / 加入房间
 * @param {Object} params
 * @param {string} params.roomId 房间 ID
 * @param {string|number} params.inviterId 邀请人(房主)的用户 ID
 */
export function listenTogetherAccept(params) {
  return request({
    url: '/listentogether/accept',
    method: 'get',
    params: {
      refer: 'songplay_more',
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 结束 / 退出一起听房间
 * @param {Object} params
 * @param {string} params.roomId 房间 ID
 */
export function listenTogetherEnd(params) {
  return request({
    url: '/listentogether/end',
    method: 'get',
    params: {
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 获取当前一起听状态（是否在房间、房间成员等）
 */
export function listenTogetherStatus() {
  return request({
    url: '/listentogether/status',
    method: 'get',
    params: {
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 发送一起听心跳
 * @param {Object} params
 * @param {string} params.roomId 房间 ID
 * @param {string|number} params.songId 当前歌曲 ID
 * @param {string} params.playStatus PLAY / PAUSE
 * @param {number} params.progress 播放进度(毫秒)
 */
export function listenTogetherHeartbeat(params) {
  return request({
    url: '/listentogether/heatbeat',
    method: 'get',
    params: {
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 上报播放指令
 * @param {Object} params
 * @param {string} params.roomId 房间 ID
 * @param {string} params.commandType 指令类型：PLAY / PAUSE / GOTO / seek 等
 * @param {number} params.progress 播放进度(毫秒)
 * @param {string} params.playStatus PLAY / PAUSE
 * @param {string|number} params.formerSongId 切换前歌曲 ID（-1 表示无）
 * @param {string|number} params.targetSongId 目标歌曲 ID
 * @param {number} params.clientSeq 客户端递增序号
 */
export function listenTogetherPlayCommand(params) {
  return request({
    url: '/listentogether/play/command/report',
    method: 'get',
    params: {
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 获取房间当前播放列表
 * @param {Object} params
 * @param {string} params.roomId 房间 ID
 */
export function listenTogetherSyncPlaylistGet(params) {
  return request({
    url: '/listentogether/sync/playlist/get',
    method: 'get',
    params: {
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 上报房间播放列表变更
 * @param {Object} params
 * @param {string} params.roomId 房间 ID
 * @param {string} params.commandType 指令类型：REPLACE / PLAYMODE_CHANGE
 * @param {string|number} params.userId 发起用户 ID
 * @param {number} params.version 列表版本号(递增)
 * @param {string} params.playMode 播放模式 ORDER_LOOP / RANDOM / SINGLE_LOOP
 * @param {string} params.randomList 随机列表，歌曲 ID 逗号分隔
 * @param {string} params.displayList 展示列表，歌曲 ID 逗号分隔
 */
export function listenTogetherSyncListCommand(params) {
  return request({
    url: '/listentogether/sync/list/command/report',
    method: 'get',
    params: {
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 加入多人群房（围坐听歌 / 多人一起听）
 * 官方安卓客户端通过该接口接受多人房间邀请：
 *   POST /api/listen/together/multi/match/ack
 * 参数：roomId（uuid_时间戳）、checkToken（设备令牌，可空）、
 *       agree=true、inviterUid（邀请人用户 ID）
 * @param {Object} params
 * @param {string} params.roomId 多人房间 ID（形如 b34de63971b8576062bf1b08823605a7_1786703916799）
 * @param {string|number} params.inviterUid 邀请人(房主)的用户 ID
 * @param {boolean} [params.agree=true] 是否同意加入
 */
export function listenTogetherMultiMatchAck(params) {
  return request({
    url: '/listentogether/multi/match/ack',
    method: 'get',
    params: {
      agree: true,
      checkToken: '',
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 获取多人群房状态
 */
export function listenTogetherMultiMatchStatusGet() {
  return request({
    url: '/listentogether/multi/match/status/get',
    method: 'get',
    params: {
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 多人群房心跳（保活）
 * @param {Object} params
 * @param {string} params.roomId 多人房间 ID
 */
export function listenTogetherMultiMatchHeartbeat(params) {
  return request({
    url: '/listentogether/multi/match/heartbeat',
    method: 'get',
    params: {
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 退出多人群房
 * @param {Object} params
 * @param {string} params.roomId 多人房间 ID
 * @param {string} [params.exitType] NORMAL_END 等
 */
export function listenTogetherMultiMatchExit(params) {
  return request({
    url: '/listentogether/multi/match/exit',
    method: 'get',
    params: {
      exitType: 'NORMAL_END',
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 多人群房歌曲操作（官方安卓端通过该接口同步加歌/切歌等）
 * @param {Object} params
 * @param {string} params.roomId 多人房间 ID
 * @param {string|number} params.songId 歌曲 ID
 * @param {string} [params.operate=SONG_ADD] SONG_ADD / SONG_UP / SONG_SWITCH 等
 * @param {string|number} [params.bizId=0] 业务 ID
 */
export function listenTogetherMultiMatchSongOperate(params) {
  return request({
    url: '/listentogether/multi/match/song/operate',
    method: 'get',
    params: {
      operate: 1, // SONG_ADD（官方安卓端传整型枚举值）
      bizId: 0,
      checkToken: '',
      ...params,
      timestamp: new Date().getTime(),
    },
  });
}

/**
 * 解析网易云「一起听」分享链接 / 深链
 * 支持格式：
 *  - https://st.music.163.com/listen-together/share/?songId=xxx&roomId=yyy&inviterId=zzz
 *  - https://st.music.163.com/listen-together/multishare/index.html?roomId=xxx_ts&inviterUid=yyy&app_version=...&dlt=...
 *  - orpheus://nm/play/listenTogether?roomId=yyy&inviterId=zzz
 *  - 裸的 roomId 或 "roomId:inviterId"
 * @param {string} input
 * @returns {{roomId: string, inviterId: string|number, multi?: boolean, isFLT?: string, roomType?: string}|null}
 */
export function parseListenTogetherShareLink(input) {
  if (!input || typeof input !== 'string') return null;
  const text = input.trim();

  let url;
  try {
    url = new URL(
      text.includes('://')
        ? text
        : `https://st.music.163.com/listen-together/share/?${text}`
    );
  } catch (e) {
    return null;
  }

  const roomId = url.searchParams.get('roomId');
  const inviterId = url.searchParams.get('inviterId');
  if (roomId && inviterId) {
    return {
      roomId,
      inviterId,
      multi: isMultiRoomLink(url, roomId),
      isFLT: url.searchParams.get('isFLT'),
      roomType: url.searchParams.get('roomType'),
    };
  }

  // 兼容大小写 / 替代字段（多人群房链接用 inviterUid）
  const roomIdAlt =
    url.searchParams.get('roomId') ||
    url.searchParams.get('room_id') ||
    url.searchParams.get('rid');
  const inviterIdAlt =
    url.searchParams.get('inviterId') ||
    url.searchParams.get('inviter_id') ||
    url.searchParams.get('inviterUid') ||
    url.searchParams.get('inviter_uid') ||
    url.searchParams.get('creatorId') ||
    url.searchParams.get('creator_id') ||
    url.searchParams.get('inviterUserId') ||
    url.searchParams.get('userId');
  if (roomIdAlt && inviterIdAlt) {
    return {
      roomId: roomIdAlt,
      inviterId: inviterIdAlt,
      multi: isMultiRoomLink(url, roomIdAlt),
      isFLT: url.searchParams.get('isFLT'),
      roomType: url.searchParams.get('roomType'),
    };
  }

  // 支持 "roomId:inviterId" 形式
  const m = text.match(/^([0-9a-f_]+):(\d+)$/i);
  if (m) {
    return {
      roomId: m[1],
      inviterId: m[2],
      multi: /^[0-9a-f]{32}_\d+$/i.test(m[1]),
    };
  }

  return null;
}

/**
 * 判断是否为多人群房链接：
 *  - 路径包含 multishare
 *  - 使用 inviterUid 参数
 *  - roomId 形如 32位hex_时间戳（多人群房 ID 格式）
 */
function isMultiRoomLink(url, roomId) {
  if (!url) return false;
  const path = url.pathname || '';
  if (path.includes('multishare')) return true;
  if (url.searchParams.get('inviterUid')) return true;
  if (roomId && /^[0-9a-f]{32}_\d+$/i.test(roomId)) return true;
  return false;
}
