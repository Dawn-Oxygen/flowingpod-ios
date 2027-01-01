import 'package:flowingpod/core/models/netease_radio.dart';
import 'package:flowingpod/features/login/netease_login_page.dart';
import 'package:flowingpod/features/podcast/radio_tile.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/podcast_controllers.dart';
import 'package:flowingpod/widgets/player_scaffold.dart';
import 'package:flowingpod/widgets/section_header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 播客电台首页：推荐、分类与我的订阅。
class PodcastPage extends StatelessWidget {
  const PodcastPage({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: PlayerScaffold(
      title: const Text('播客电台'),
      bottom: const TabBar(
        tabs: [
          Tab(text: '推荐'),
          Tab(text: '分类'),
          Tab(text: '订阅'),
        ],
      ),
      body: const TabBarView(
        children: [_RecommendedTab(), _CategoriesTab(), _SubscribedTab()],
      ),
    ),
  );
}

class _RecommendedTab extends ConsumerWidget {
  const _RecommendedTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recommended = ref.watch(recommendedRadiosProvider);
    final hot = ref.watch(djHotRadiosProvider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(recommendedRadiosProvider);
        ref.invalidate(djHotRadiosProvider);
        await ref.read(recommendedRadiosProvider.future);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          ..._section(
            '推荐电台',
            recommended,
            () => ref.invalidate(recommendedRadiosProvider),
          ),
          ..._section(
            '热门电台',
            hot,
            () => ref.invalidate(djHotRadiosProvider),
          ),
        ],
      ),
    );
  }

  List<Widget> _section(
    String title,
    AsyncValue<List<NeteaseRadio>> state,
    VoidCallback onRetry,
  ) {
    final children = <Widget>[SectionHeader(title: title)];
    if (state.isLoading && !state.hasValue) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
      return children;
    }
    if (state.hasError) {
      children.add(
        ListTile(
          title: Text('加载失败：${state.error}'),
          trailing: TextButton(onPressed: onRetry, child: const Text('重试')),
        ),
      );
      return children;
    }
    final radios = state.value ?? const <NeteaseRadio>[];
    if (radios.isEmpty) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('暂无电台'),
        ),
      );
      return children;
    }
    for (final radio in radios) {
      children.add(RadioTile(radio: radio));
    }
    return children;
  }
}

class _CategoriesTab extends ConsumerStatefulWidget {
  const _CategoriesTab();

  @override
  ConsumerState<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends ConsumerState<_CategoriesTab> {
  int? _selectedId;

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(djCategoriesProvider);
    return categoriesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('分类加载失败：$error'),
            ),
            TextButton(
              onPressed: () => ref.invalidate(djCategoriesProvider),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
      data: (categories) {
        if (categories.isEmpty) {
          return const Center(child: Text('暂无电台分类'));
        }
        final selectedId = _selectedId ?? categories.first.id;
        final radiosAsync = ref.watch(djCategoryRadiosProvider(selectedId));
        return Column(
          children: [
            SizedBox(
              height: 56,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final category = categories[index];
                  return ChoiceChip(
                    label: Text(category.name),
                    selected: category.id == selectedId,
                    onSelected: (_) =>
                        setState(() => _selectedId = category.id),
                  );
                },
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(djCategoryRadiosProvider(selectedId));
                  await ref.read(djCategoryRadiosProvider(selectedId).future);
                },
                child: radiosAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: Text('加载失败：$error')),
                      ),
                    ],
                  ),
                  data: (radios) => radios.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(child: Text('该分类暂无电台')),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(bottom: 16),
                          itemCount: radios.length,
                          itemBuilder: (context, index) =>
                              RadioTile(radio: radios[index]),
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SubscribedTab extends ConsumerWidget {
  const _SubscribedTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(
      neteaseAuthProvider.select((state) => state.isLoggedIn),
    );
    if (!loggedIn) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('登录网易云账号后查看收藏的电台'),
            const SizedBox(height: 12),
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
      );
    }
    final subscribed = ref.watch(subscribedRadiosProvider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(subscribedRadiosProvider);
        await ref.read(subscribedRadiosProvider.future);
      },
      child: subscribed.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text('订阅加载失败：$error')),
            ),
          ],
        ),
        data: (radios) => radios.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('还没有收藏的电台')),
                  ),
                ],
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: radios.length,
                itemBuilder: (context, index) => RadioTile(radio: radios[index]),
              ),
      ),
    );
  }
}
