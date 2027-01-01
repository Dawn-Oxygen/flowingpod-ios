import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/features/login/netease_login_page.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 网易云盘音乐（参考 SPlayer / VutronMusic 的云盘音乐播放）。
class CloudMusicPage extends ConsumerStatefulWidget {
  const CloudMusicPage({super.key});

  @override
  ConsumerState<CloudMusicPage> createState() => _CloudMusicPageState();
}

class _CloudMusicPageState extends ConsumerState<CloudMusicPage> {
  static const int _pageSize = 30;

  final ScrollController _controller = ScrollController();
  final List<MediaTrack> _items = [];
  bool _loading = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    if (ref.read(neteaseAuthProvider).isLoggedIn) _loadMore();
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    if (_controller.position.pixels >=
        _controller.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(neteaseRepositoryProvider)
          .fetchUserCloud(limit: _pageSize, offset: _items.length);
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _hasMore = page.length >= _pageSize;
      });
    } on BiliApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '云盘加载失败');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _items.clear();
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _play(int index) async {
    await ref
        .read(playerStateProvider.notifier)
        .playTracks(_items, startIndex: index);
    if (!mounted) return;
    await openPlayerIfEnabled(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = ref.watch(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
    );
    ref.listen<bool>(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
      (previous, next) {
        if (next && previous != true && _items.isEmpty && !_loading) {
          _hasMore = true;
          _loadMore();
        }
      },
    );

    return PlayerScaffold(
      title: const Text('我的云盘'),
      actions: [
        if (loggedIn && _items.isNotEmpty)
          IconButton(
            tooltip: '播放全部',
            icon: const Icon(Icons.play_circle_outline_rounded),
            onPressed: () => _play(0),
          ),
        if (loggedIn)
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _refresh,
          ),
      ],
      body: !loggedIn
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('登录网易云账号后查看你的云盘音乐'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const NeteaseLoginPage(),
                      ),
                    ),
                    child: const Text('去登录'),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.builder(
                controller: _controller,
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: _items.isEmpty ? 1 : _items.length + 1,
                itemBuilder: (context, index) {
                  if (_items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                        child: _loading
                            ? const CircularProgressIndicator()
                            : Text(_error ?? '云盘里还没有音乐'),
                      ),
                    );
                  }
                  if (index == _items.length) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: _loading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : _error != null
                            ? TextButton(
                                onPressed: _loadMore,
                                child: Text(_error!),
                              )
                            : Text(
                                _hasMore ? '' : '没有更多了',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                      ),
                    );
                  }
                  final track = _items[index];
                  return TrackTile(
                    track: track,
                    showSource: false,
                    onTap: () => _play(index),
                    onLongPress: () =>
                        showTrackActions(context, ref, track: track),
                  );
                },
              ),
            ),
    );
  }
}
