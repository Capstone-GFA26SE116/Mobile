import '../../../core/widgets/main_top_header.dart';
import 'work_hub_screen.dart';
import '../../focus/widgets/pending_focus_review.dart';
import '../../focus/data/focus_repository.dart';

import 'package:flutter/material.dart';

import '../../copilot/screens/copilot_screen.dart';
import '../../dashboard/screens/dashboard_screen.dart';
import '../../focus/logic/focus_session_controller.dart';
import '../../focus/widgets/focus_timer_bar.dart';
import '../../notifications/logic/notification_controller.dart';
import '../../groups/logic/group_focus_tracker.dart';
import '../../schedule/screens/schedule_screen.dart';

class MainShellScreen extends StatefulWidget {
  final int initialIndex;

  const MainShellScreen({super.key, this.initialIndex = 0});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen>
    with WidgetsBindingObserver {
  bool reviewing = false;
  Future<void> review() async {
    if (reviewing) return;
    reviewing = true;
    try {
      final repo = FocusRepository();
      for (final item in await repo.getPendingConfirmations()) {
        if (!mounted || ModalRoute.of(context)?.isActive != true) break;
        final done = await showDialog<bool>(
          context: context,
          builder: (_) => PendingFocusReview(item: item, repo: repo),
        );
        if (done != true) break;
      }
    } finally {
      reviewing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      FocusSessionController().refreshCurrentSession(silent: true);
      GroupFocusTracker.instance.refresh();
      review();
    }
  }

  @override
  void dispose() {
    FocusSessionController().timeouts.removeListener(review);
    GroupFocusTracker.instance.detach();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  static const labels = ['Today', 'Schedule', 'Work', 'AI Chat'];
  late int index;
  final visited = <int>{};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusSessionController().timeouts.addListener(review);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) review();
    });
    index = widget.initialIndex.clamp(0, 3);
    visited.add(index);
    GroupFocusTracker.instance.attach();
    FocusSessionController().init();
    NotificationController().init();
  }

  void select(int i) => setState(() {
    index = i;
    visited.add(i);
  });
  Widget tab(int i) => switch (i) {
    0 => DashboardScreen(onNavigateToSchedule: () => select(1)),
    1 => const ScheduleScreen(),
    2 => const WorkHubScreen(),
    _ => const CopilotScreen(),
  };
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: MainTopHeader(title: labels[index]),
    body: IndexedStack(
      index: index,
      children: [
        for (var i = 0; i < 4; i++)
          visited.contains(i) ? tab(i) : const SizedBox.shrink(),
      ],
    ),
    bottomNavigationBar: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const FocusTimerBar(),
        NavigationBar(
          selectedIndex: index,
          onDestinationSelected: select,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.today_outlined),
              label: 'Today',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              label: 'Schedule',
            ),
            NavigationDestination(
              icon: Icon(Icons.work_outline),
              label: 'Work',
            ),
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline),
              label: 'AI Chat',
            ),
          ],
        ),
      ],
    ),
  );
}
