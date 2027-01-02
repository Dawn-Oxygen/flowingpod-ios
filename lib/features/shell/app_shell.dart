import 'dart:async';

import 'package:flowingpod/core/models/app_update.dart';
import 'package:flowingpod/core/models/update_check_frequency.dart';
import 'package:flowingpod/core/utils/responsive.dart';
import 'package:flowingpod/features/home/home_page.dart';
import 'package:flowingpod/features/library/library_page.dart';
import 'package:flowingpod/features/profile/profile_page.dart';
import 'package:flowingpod/state/notification_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flowingpod/state/update_controller.dart';
import 'package:flowingpod/widgets/mini_player.dart';
import 'package:flowingpod/widgets/update_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Root navigation: a tab bar at the bottom and the persistent mini player
/// directly above it.
///
/// The mini player is part of the page body, so tab content is laid out in the
/// remaining space and can never be hidden behind it.
///
/// This widget also drives the automatic update check and shows the update
/// prompt, so a check runs whether or not the 关于 page is open.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const List<Widget> _pages = [
    HomePage(),
    LibraryPage(),
    ProfilePage(),
  ];

  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reschedule());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Checks now when the last check is stale enough, then keeps a timer running
  /// for the frequency's interval while the app stays open.
  void _reschedule() {
    if (!mounted) return;
    _timer?.cancel();
    _timer = null;

    final frequency = ref.read(updateFrequencyProvider);
    final staleness = frequency.staleness;
    if (staleness == null) return; // 从不

    final lastCheck = ref.read(settingsRepositoryProvider).loadLastUpdateCheck();
    final due =
        lastCheck == null || DateTime.now().difference(lastCheck) >= staleness;
    if (due) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runCheck());
    }

    final period = frequency.period;
    if (period != null) {
      _timer = Timer.periodic(period, (_) => _runCheck());
    }
  }

  void _runCheck() {
    if (!mounted) return;
    ref.read(updateControllerProvider.notifier).checkNow();
  }

  Future<void> _announce(AppUpdate update) async {
    if (!mounted) return;
    await showUpdateDialog(
      context,
      update: update,
      currentVersion: ref.read(packageInfoProvider).version,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<UpdateCheckFrequency>(
      updateFrequencyProvider,
      (previous, next) => _reschedule(),
    );
    ref.listen<UpdateState>(updateControllerProvider, (previous, next) {
      final update = next.update;
      if (next.status == UpdateCheckStatus.available &&
          update != null &&
          previous?.status != UpdateCheckStatus.available) {
        _announce(update);
      }
    });

    final unread = ref.watch(totalUnreadProvider);
    // The Scaffold hands its body a MediaQuery that already has the bottom
    // padding and the keyboard inset taken out, because it reserves that space
    // itself for the navigation bar. Rebuilding the MediaQuery here — this
    // context sits above the Scaffold — would put the keyboard inset back, and
    // each page would then subtract it a second time and leave a blank band
    // the height of the keyboard above the keyboard.
    Widget content = Column(
      children: [
        Expanded(
          child: IndexedStack(index: _index, children: _pages),
        ),
        const MiniPlayer(),
      ],
    );

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < wideLayoutBreakpoint) return content;
          // 宽屏（平板 / 横屏）：侧边导航栏 + 内容区，底部不再占用高度。
          return Row(
            children: [
              SafeArea(
                right: false,
                child: NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (index) =>
                      setState(() => _index = index),
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    const NavigationRailDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: Text('首页'),
                    ),
                    const NavigationRailDestination(
                      icon: Icon(Icons.library_music_outlined),
                      selectedIcon: Icon(Icons.library_music_rounded),
                      label: Text('媒体库'),
                    ),
                    NavigationRailDestination(
                      icon: _TabBadge(
                        count: unread,
                        child: const Icon(Icons.person_outline_rounded),
                      ),
                      selectedIcon: _TabBadge(
                        count: unread,
                        child: const Icon(Icons.person_rounded),
                      ),
                      label: const Text('我的'),
                    ),
                  ],
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: content),
            ],
          );
        },
      ),
      bottomNavigationBar: MediaQuery.sizeOf(context).width <
              wideLayoutBreakpoint
          ? NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (index) =>
                  setState(() => _index = index),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: '首页',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.library_music_outlined),
                  selectedIcon: Icon(Icons.library_music_rounded),
                  label: '媒体库',
                ),
                NavigationDestination(
                  icon: _TabBadge(
                    count: unread,
                    child: const Icon(Icons.person_outline_rounded),
                  ),
                  selectedIcon: _TabBadge(
                    count: unread,
                    child: const Icon(Icons.person_rounded),
                  ),
                  label: '我的',
                ),
              ],
            )
          : null,
    );
  }
}

/// 底部导航图标上的未读角标。
class _TabBadge extends StatelessWidget {
  const _TabBadge({required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    label: Text(count > 99 ? '99+' : '$count'),
    child: child,
  );
}
