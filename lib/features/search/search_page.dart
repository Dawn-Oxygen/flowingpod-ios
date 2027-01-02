import 'package:flowingpod/core/models/media_track.dart';
import 'package:flowingpod/features/player/player_navigation.dart';
import 'package:flowingpod/features/search/netease_hot_search.dart';
import 'package:flowingpod/features/search/netease_typed_results.dart';
import 'package:flowingpod/state/player_controller.dart';
import 'package:flowingpod/state/search_controller.dart';
import 'package:flowingpod/state/search_history_controller.dart';
import 'package:flowingpod/state/settings_controller.dart';
import 'package:flowingpod/widgets/track_action_menu.dart';
import 'package:flowingpod/widgets/track_tile.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Searches NetEase songs (plus artist/album/playlist categories) and plays audio.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final TextEditingController _queryController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _queryController.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _queryController
      ..removeListener(_onQueryChanged)
      ..dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    setState(() {});
  }

  /// Runs a search and records the keyword when history is enabled.
  void _searchWith(String keyword) {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    if (_queryController.text != trimmed) {
      _queryController.value = TextEditingValue(
        text: trimmed,
        selection: TextSelection.collapsed(offset: trimmed.length),
      );
    }
    FocusScope.of(context).unfocus();
    if (ref.read(recordSearchHistoryProvider)) {
      ref.read(searchHistoryProvider.notifier).record(trimmed);
    }
    ref.read(searchControllerProvider.notifier).search(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final hasQuery = _queryController.text.trim().isNotEmpty;
    final defaultKeyword =
        ref.watch(defaultSearchKeywordProvider).value ?? '';
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _queryController,
          textInputAction: TextInputAction.search,
          onSubmitted: _searchWith,
          decoration: InputDecoration(
            hintText: defaultKeyword.isEmpty
                ? '搜索网易云音乐'
                : '搜索网易云音乐 · $defaultKeyword',
            border: InputBorder.none,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '搜索',
            icon: const Icon(Icons.search_rounded),
            onPressed: () => _searchWith(_queryController.text),
          ),
          if (hasQuery)
            IconButton(
              tooltip: '清除',
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                _queryController.clear();
                ref.read(searchControllerProvider.notifier).clear();
              },
            ),
        ],
      ),
      body: _SearchTab(query: _queryController, onSearch: _searchWith),
    );
  }
}

/// NetEase search results with category filter bar and suggestion overlay.
class _SearchTab extends ConsumerStatefulWidget {
  const _SearchTab({required this.query, required this.onSearch});

  /// The query is observed through a listenable so typing does not rebuild
  /// the result list; only the suggestion overlay follows the text.
  final ValueListenable<TextEditingValue> query;
  final ValueChanged<String> onSearch;

  @override
  ConsumerState<_SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends ConsumerState<_SearchTab> {
  final ScrollController _scrollController = ScrollController();
  NeteaseSearchCategory _category = NeteaseSearchCategory.song;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_category != NeteaseSearchCategory.song) return;
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 400) {
      ref.read(searchControllerProvider.notifier).loadMore();
    }
  }

  Future<void> _play(int index, List<MediaTrack> results) async {
    final track = results[index];
    await ref.read(playerStateProvider.notifier).playTrack(track);
    if (!mounted) return;
    await openPlayerIfEnabled(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(searchControllerProvider);
    final results = state.results;
    final body = _SearchBody(
      state: state,
      scrollController: _scrollController,
      onRetry: () => ref
          .read(searchControllerProvider.notifier)
          .search(state.keyword),
      onLoadMore: () =>
          ref.read(searchControllerProvider.notifier).loadMore(),
      onPlay: (index) => _play(index, results),
      onLongPress: (index) =>
          showTrackActions(context, ref, track: results[index]),
    );

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.query,
      builder: (context, value, child) {
        final term = value.text.trim();
        if (term.isEmpty && state.results.isEmpty && !state.loading) {
          final history = ref.watch(searchHistoryProvider);
          return NeteaseEmptySearchView(
            history: history,
            onSelected: widget.onSearch,
            onClearHistory: () =>
                ref.read(searchHistoryProvider.notifier).clear(),
          );
        }
        final showSuggestions =
            _category == NeteaseSearchCategory.song &&
            term.isNotEmpty &&
            term != state.keyword;
        if (showSuggestions) {
          return _SuggestionList(term: term, onSelected: widget.onSearch);
        }
        return child!;
      },
      child: Column(
        children: [
          NeteaseCategoryBar(
            selected: _category,
            onSelected: (c) => setState(() => _category = c),
          ),
          Expanded(
            child: _category == NeteaseSearchCategory.song
                ? body
                : NeteaseTypedResults(
                    category: _category,
                    keyword: state.keyword,
                  ),
          ),
        ],
      ),
    );
  }
}

class _SuggestionList extends ConsumerWidget {
  const _SuggestionList({required this.term, required this.onSelected});

  final String term;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestions = ref.watch(searchSuggestionsProvider(term));

    return suggestions.when(
      // Stay blank rather than flashing a spinner on every keystroke.
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (items) => items.isEmpty
          ? const SizedBox.shrink()
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) => ListTile(
                dense: true,
                leading: const Icon(Icons.search_rounded, size: 20),
                title: Text(
                  items[index],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => onSelected(items[index]),
              ),
            ),
    );
  }
}

class _SearchBody extends StatelessWidget {
  const _SearchBody({
    required this.state,
    required this.scrollController,
    required this.onRetry,
    required this.onLoadMore,
    required this.onPlay,
    required this.onLongPress,
  });

  final SearchState state;
  final ScrollController scrollController;
  final VoidCallback onRetry;
  final VoidCallback onLoadMore;
  final void Function(int index) onPlay;
  final void Function(int index) onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (state.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.results.isEmpty) {
      return _CenteredMessage(
        icon: Icons.error_outline_rounded,
        message: state.error!,
        action: TextButton(onPressed: onRetry, child: const Text('重试')),
      );
    }
    if (state.keyword.isEmpty) {
      return const _CenteredMessage(
        icon: Icons.search_rounded,
        message: '输入关键词搜索',
      );
    }
    if (state.isEmptyResult) {
      return const _CenteredMessage(
        icon: Icons.sentiment_dissatisfied_rounded,
        message: '没有找到相关内容，换个关键词试试',
      );
    }

    final hasFooter = state.hasMore || state.loadingMore || state.error != null;
    return ListView.builder(
      controller: scrollController,
      itemCount: state.results.length + (hasFooter ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= state.results.length) {
          if (state.error != null) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  Text(state.error!, style: theme.textTheme.bodySmall),
                  TextButton(onPressed: onLoadMore, child: const Text('重试')),
                ],
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: state.loadingMore
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : Text('上拉加载更多', style: theme.textTheme.bodySmall),
            ),
          );
        }
        return TrackTile(
          track: state.results[index],
          onTap: () => onPlay(index),
          onLongPress: () => onLongPress(index),
        );
      },
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  /// Centred while there is room, scrollable once the on-screen keyboard leaves
  /// less space than the content needs, so the page can never overflow.
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 48,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 12),
                Text(message, textAlign: TextAlign.center),
                if (action != null) ...[const SizedBox(height: 12), action!],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
