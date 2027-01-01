import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/core/models/netease_radio.dart';
import 'package:flowingpod/core/utils/formatters.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/podcast_controllers.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/widgets/cover_image.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 电台详情与节目列表。
class RadioDetailPage extends ConsumerStatefulWidget {
  const RadioDetailPage({super.key, required this.radioId, this.initial});

  final int radioId;

  /// Data already loaded by the list that opened this page, shown while the
  /// detail request is in flight.
  final NeteaseRadio? initial;

  @override
  ConsumerState<RadioDetailPage> createState() => _RadioDetailPageState();
}

class _RadioDetailPageState extends ConsumerState<RadioDetailPage> {
  bool _busy = false;
  bool? _subscribedOverride;

  Future<void> _toggleSubscribe(NeteaseRadio radio) async {
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      _toast('请先登录网易云账号');
      return;
    }
    final next = !(_subscribedOverride ?? radio.subscribed);
    setState(() => _busy = true);
    try {
      await ref
          .read(neteaseRepositoryProvider)
          .subscribeRadio(radio.id, subscribe: next);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _subscribedOverride = next;
      });
      ref.invalidate(radioDetailProvider(widget.radioId));
      ref.invalidate(subscribedRadiosProvider);
      _toast(next ? '已收藏电台' : '已取消收藏电台');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(error.message);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _play(List<NeteaseDjProgram> programs, int index) {
    final playable = <MediaTrack>[];
    var startIndex = 0;
    for (var i = 0; i < programs.length; i++) {
      final track = programs[i].track;
      if (track == null) continue;
      if (i == index) startIndex = playable.length;
      playable.add(track);
    }
    if (playable.isEmpty) return;
    ref
        .read(playerStateProvider.notifier)
        .playTracks(playable, startIndex: startIndex);
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(radioDetailProvider(widget.radioId));
    final radio = detailAsync.value ?? widget.initial;
    final programsAsync = ref.watch(radioProgramsProvider(widget.radioId));
    return PlayerScaffold(
      title: Text(radio?.name ?? '电台详情'),
      body: radio == null
          ? (detailAsync.hasError
                ? Center(child: Text('电台加载失败：${detailAsync.error}'))
                : const Center(child: CircularProgressIndicator()))
          : Column(
              children: [
                _RadioHeader(
                  radio: radio,
                  subscribed: _subscribedOverride ?? radio.subscribed,
                  busy: _busy,
                  onToggle: () => _toggleSubscribe(radio),
                ),
                Expanded(
                  child: programsAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text('节目加载失败：$error'),
                          ),
                          TextButton(
                            onPressed: () =>
                                ref.invalidate(radioProgramsProvider(widget.radioId)),
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    ),
                    data: (programs) => programs.isEmpty
                        ? const Center(child: Text('该电台暂无节目'))
                        : ListView.separated(
                            itemCount: programs.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1, indent: 84),
                            itemBuilder: (context, index) => _ProgramTile(
                              program: programs[index],
                              onTap: () => _play(programs, index),
                            ),
                          ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _RadioHeader extends StatelessWidget {
  const _RadioHeader({
    required this.radio,
    required this.subscribed,
    required this.busy,
    required this.onToggle,
  });

  final NeteaseRadio radio;
  final bool subscribed;
  final bool busy;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = <String>[
      if (radio.djName.isNotEmpty) radio.djName,
      if (radio.programCount > 0) '${radio.programCount} 期节目',
      if (radio.subCount > 0) '${Formatters.count(radio.subCount)} 订阅',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CoverImage(url: radio.coverUrl, size: 96, radius: 16),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      radio.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        meta.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    if (radio.description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        radio.description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: busy ? null : onToggle,
            icon: Icon(
              subscribed
                  ? Icons.check_rounded
                  : Icons.add_rounded,
            ),
            label: Text(subscribed ? '已收藏电台' : '收藏电台'),
          ),
        ],
      ),
    );
  }
}

class _ProgramTile extends StatelessWidget {
  const _ProgramTile({required this.program, required this.onTap});

  final NeteaseDjProgram program;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (program.radioName.isNotEmpty) program.radioName,
      Formatters.duration(program.duration),
      if (program.playCount > 0) '${Formatters.count(program.playCount)} 播放',
    ];
    return ListTile(
      leading: CoverImage(url: program.coverUrl, size: 56, radius: 8),
      title: Text(program.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        parts.join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: onTap,
    );
  }
}
