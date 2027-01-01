import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/netease_discovery.dart';
import 'package:flowingpod/features/discovery/album_page.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 收藏的专辑列表页（网易云 `/album/sublist`）。
class SubscribedAlbumsPage extends ConsumerStatefulWidget {
  const SubscribedAlbumsPage({super.key});

  @override
  ConsumerState<SubscribedAlbumsPage> createState() =>
      _SubscribedAlbumsPageState();
}

class _SubscribedAlbumsPageState extends ConsumerState<SubscribedAlbumsPage> {
  List<NeteaseAlbumCard> _albums = const [];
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
      final albums = await ref
          .read(neteaseRepositoryProvider)
          .fetchSubscribedAlbums(limit: 1000);
      if (!mounted) return;
      setState(() {
        _albums = albums;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '收藏专辑加载失败';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PlayerScaffold(
      title: Text('收藏的专辑 (${_albums.length})'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _error != null && _albums.isEmpty
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(child: Text(_error!)),
                        ),
                        Center(
                          child: TextButton(
                            onPressed: _load,
                            child: const Text('重试'),
                          ),
                        ),
                      ],
                    )
                  : _albums.isEmpty
                  ? ListView(
                      children: const [
                        Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: Text('还没有收藏的专辑')),
                        ),
                      ],
                    )
                  : ListView.builder(
                      itemCount: _albums.length,
                      itemBuilder: (context, index) {
                        final album = _albums[index];
                        return ListTile(
                          leading: CoverImage(
                            url: album.picUrl,
                            size: 52,
                            radius: 8,
                          ),
                          title: Text(
                            album.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(album.artistName),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AlbumPage(
                                albumId: album.id,
                                albumName: album.name,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
