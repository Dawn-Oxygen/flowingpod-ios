import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/core/models/netease_mv.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/features/discovery/comments_page.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

typedef MvVideoBuilder = Widget Function(BuildContext context, String url);

/// MV 播放页：解析播放地址并用 `video_player` 播放，支持进度拖动与评论。
class MvPlayerPage extends ConsumerStatefulWidget {
  const MvPlayerPage({
    super.key,
    required this.mvId,
    required this.title,
    this.videoBuilder,
  });

  final int mvId;
  final String title;

  /// 测试注入点：传入后替代原生视频画面。
  final MvVideoBuilder? videoBuilder;

  @override
  ConsumerState<MvPlayerPage> createState() => _MvPlayerPageState();
}

class _MvPlayerPageState extends ConsumerState<MvPlayerPage> {
  String? _url;
  NeteaseMv? _mv;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(neteaseRepositoryProvider);
      final url = await repo.fetchMvUrl(widget.mvId);
      NeteaseMv? mv;
      try {
        mv = await repo.fetchMvDetail(widget.mvId);
      } catch (_) {
        // Detail is optional: playback only needs the resolved URL.
      }
      if (!mounted) return;
      setState(() {
        _url = url;
        _mv = mv;
        _loading = false;
        _error = url == null || url.isEmpty ? '该 MV 暂无可用播放地址' : null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'MV 加载失败，请稍后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mv = _mv;
    final title = mv != null && mv.name.isNotEmpty ? mv.name : widget.title;
    final url = _url;
    final scheme = Theme.of(context).colorScheme;
    return PlayerScaffold(
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: 'MV 评论',
          icon: const Icon(Icons.forum_outlined),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CommentsPage(
                title: title,
                type: CommentResourceType.mv,
                resourceId: widget.mvId,
              ),
            ),
          ),
        ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: Center(
                    child: _error != null || url == null
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _error ?? '该 MV 暂无可用播放地址',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(color: scheme.onSurfaceVariant),
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: _load,
                                  child: const Text('重试'),
                                ),
                              ],
                            ),
                          )
                        : widget.videoBuilder != null
                        ? widget.videoBuilder!(context, url)
                        : _MvVideoSurface(url: url),
                  ),
                ),
                if (mv != null) _MvInfo(mv: mv),
              ],
            ),
    );
  }
}

class _MvInfo extends StatelessWidget {
  const _MvInfo({required this.mv});

  final NeteaseMv mv;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = <String>[
      if (mv.artistName.isNotEmpty) mv.artistName,
      if (mv.duration > Duration.zero) Formatters.duration(mv.duration),
      if (mv.playCount > 0) '${Formatters.count(mv.playCount)}播放',
    ];
    if (details.isEmpty && mv.briefDesc.isEmpty) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (details.isNotEmpty)
              Text(
                details.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (mv.briefDesc.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                mv.briefDesc,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MvVideoSurface extends StatefulWidget {
  const _MvVideoSurface({required this.url});

  final String url;

  @override
  State<_MvVideoSurface> createState() => _MvVideoSurfaceState();
}

class _MvVideoSurfaceState extends State<_MvVideoSurface> {
  static const Map<String, String> _headers = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
    'Referer': 'https://music.163.com/',
  };

  late final VideoPlayerController _controller;
  bool _initialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.url),
      httpHeaders: _headers,
    );
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _controller.initialize();
      if (!mounted) return;
      setState(() => _initialized = true);
      await _controller.play();
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '视频播放失败');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Center(child: Text(_error!));
    if (!_initialized) return const Center(child: CircularProgressIndicator());
    final aspect = _controller.value.aspectRatio > 0
        ? _controller.value.aspectRatio
        : 16 / 9;
    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            VideoPlayer(_controller),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ColoredBox(
                color: Colors.black54,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    VideoProgressIndicator(
                      _controller,
                      allowScrubbing: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                    ),
                    ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: _controller,
                      builder: (context, value, _) {
                        final playing = value.isPlaying;
                        final total = value.duration;
                        final position = value.position > total
                            ? total
                            : value.position;
                        return Row(
                          children: [
                            IconButton(
                              tooltip: playing ? '暂停' : '播放',
                              icon: Icon(
                                playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Colors.white,
                              ),
                              onPressed: () =>
                                  playing ? _controller.pause() : _controller.play(),
                            ),
                            Expanded(
                              child: Text(
                                '${Formatters.duration(position)} / ${Formatters.duration(total)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
