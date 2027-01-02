# FlowingPod 待办（TODO）

> 基于 v1.13.0+19（commit 见 git log）代码实测盘点，对照原版网易云音乐。
> 仅记录未完成项；已完成功能见 `README.md`。

## 一、原 A–E 缺口清单收尾状态

原清单 A1–A3、B1–B5、C1–C4、D1、E1–E6 中，E4 系统分享面板已于 v1.10.0 完成；仅剩系统级集成项：

- [ ] **A4 CarPlay 支持** — 需新增 Swift 原生 CarPlay 场景与模板界面（P3，本机无 Xcode 无法本地验证）
- [ ] **A4 AirPlay 显式按钮** — 音频输出路由切换 UI（P3，原生成本高）
- [ ] **E6 iOS 均衡器原生实现** — 目前 iOS 点击均衡器仅提示「仅 Android 平台可用」，软件均衡需 Swift AudioUnit（P3）

已按要求**不做**：桌面小组件（WidgetKit）、灵动岛 / 锁屏歌词（Live Activities）。

## 二、对照原版网易云的新增缺口

### P1 — 已完成（v1.10.0+16）

| 状态 | 功能 | 实现说明 |
| --- | --- | --- |
| [x] | 歌单广场（分类歌单） | `/playlist/catlist` + `/top/playlist`，首页「歌单广场」入口，分组 / 分类筛选、最热 / 最新排序与滚动分页 |
| [x] | 新歌速递 / 新碟上架 | `/personalized/newsong` + `/top/album`，首页「新歌新碟」入口，双 Tab 页面 |
| [x] | 歌词音译（罗马音） | `/song/lyric/v1` 解析 `romalrc`，歌词工具栏「显示音译」开关（持久化），复制歌词包含音译 |
| [x] | 下载音质设置 | 设置 → 下载与缓存 →「下载音质」，歌单批量下载与下载音质面板默认使用该设置 |
| [x] | 歌手「全部歌曲」分页 | `/artist/songs`，歌手页「全部歌曲」Tab 滚动分页加载 |
| [x] | 播放队列增强 | 播放列表支持拖动排序与「下一首播放」插播 |
| [x] | 消息未读角标 | 私信会话 / 通知与 @我未读数、首页顶部消息入口角标与底部「首页」Tab 角标，打开后标记已读（v1.13.0 起消息入口从「我的」迁至首页） |
| [x] | E4 系统分享面板 | `share_plus`：歌曲 / 歌单链接、已下载音频文件（长按菜单「分享文件」）、歌词海报「分享图片」 |

### P2 — 中等成本，需新协议或新页面

| 状态 | 功能 | 说明 / 风险 |
| --- | --- | --- |
| [x] | 云盘上传 | 已实现 `/api/cloud/upload/check` → `/nos/token/alloc` → NOS 上传 → `/api/upload/cloud/info/v2` → `/api/cloud/pub/v2`，云盘页「上传到云盘」带进度条；云盘歌曲支持「匹配歌曲」（搜索并调用 `/cloud/user/song/match`） |
| [x] | 歌词搜索、搜索发现 | 搜索分类新增「歌词」（type 1006，展示命中片段）；空搜索页新增「搜索发现」关键词与默认搜索词提示（`/api/search/defaultkeyword/get`） |
| [x] | iPad / 横屏自适应 | 宽屏（≥720dp）使用侧边 `NavigationRail`；歌单广场 / 新碟 / 专辑 / 排行榜网格按宽度自适应列数；手机横屏播放页改为封面 / 歌词在左、控制区在右 |
| [x] | 一起听（听歌房间） | 已基于官方 HTTP 接口实现：`/api/listen/together/room/create`、`/play/invitation/accept`、`/room/check`、`/end/v2`、`/heartbeat`、`/play/command/report`、`/sync/playlist/get`、`/sync/list/command/report` 与 `/listen/together/status/get`；首页「一起听」入口（v1.13.0 起从「我的」迁至首页），支持创建 / 加入（链接或 `roomId:inviterId`）、成员与房主展示、复制邀请链接、同步当前队列 / 播放状态、每 5 秒轮询并应用他人指令 + 心跳。官方客户端实时指令走网易云信 NIM，本实现为 HTTP 轮询，需真机双账号验证 |
| [x] | 动态发布图片 | 已实现纯文本与最多 9 张配图发布：`/nos/token/alloc`（`yyimgs`）→ NOS 上传 → `/upload/event/img/v1` 登记 → `/share/friends/resource`（weapi 优先、eapi 兜底）；动态页「发布动态」入口与 [event_composer_page.dart](lib/features/moments/event_composer_page.dart) |
| [ ] | 评论发表图片 | 评论可浏览图片但暂不支持带图发送：公开参考中未找到评论图片的上传 / 提交字段（仅见响应字段 `contentPicUrl`/`contentPicNosKey`），需真机抓包确认后再接入 |

### P3 — 高成本或商业/内容重，暂不建议

- [ ] 听歌识曲（音频指纹算法 + `/audio/match`）
- [ ] 直播 / 云村视频号（内容重、接口杂，需登录态真机实测）
- [ ] 桌面歌词（移动端不适用）

### 明确不做

- 桌面小组件（WidgetKit）、灵动岛 / 实时活动（Live Activities）——用户明确排除
- 数字专辑、演出票务、云贝 / 会员商业化功能——README 已声明不绕过付费或会员限制

## 三、建议推进顺序

1. **已完成（v1.10.0+16）**：歌单广场 → 新歌新碟 → 歌词音译 → 下载音质设置 → 歌手全部歌曲分页 → 队列拖动排序 / 插播 → 未读角标 → 系统分享面板（`share_plus`）
2. **已完成（v1.11.0+17）**：歌词搜索 / 搜索发现 → 云盘上传与云盘匹配 → iPad / 横屏自适应
3. **已完成（v1.12.0+18）**：一起听（HTTP 轮询版）→ 动态发布图片（纯文本 + 最多 9 张配图）
4. **已完成（v1.13.0+19）**：真机问题修复（每日推荐、动态评论 threadId、eapi 播放地址、封面请求头、私信/通知/用户详情解析）→ 移除本地媒体库 → 功能入口重构（消息中心迁至首页、一起听迁至首页、「我的」分组精简）
5. **按需再做**：评论发表图片（需真机抓包确认提交字段）
6. **需要原生开发**：CarPlay、AirPlay 路由、iOS 均衡器（需 Xcode 真机验证）
