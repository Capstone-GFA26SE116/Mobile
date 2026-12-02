import '../../schedule/data/calendar_changes.dart';
import '../../groups/logic/group_focus_tracker.dart';
import '../../focus/widgets/start_focus.dart';
import '../../focus/widgets/focus_stop_bottom_sheet.dart';
import '../../groups/screens/group_work_screen.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../focus/logic/focus_session_controller.dart';
import '../../focus/screens/focus_screen.dart';
import '../data/briefing_repository.dart';
import '../data/dashboard_repository.dart';
import '../models/dashboard_models.dart';
import '../widgets/today_briefing_card.dart';
import '../widgets/upcoming_tasks.dart';
import '../widgets/dashboard_section_title.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onNavigateToSchedule;

  final DashboardRepository? repository;
  final BriefingRepository? briefingRepository;
  const DashboardScreen({
    super.key,
    this.onNavigateToSchedule,
    this.repository,
    this.briefingRepository,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  late final DashboardRepository _repository =
      widget.repository ?? DashboardRepository();
  // W6-02: built lazily so tests and screens without the card never need the AI config.
  late final BriefingRepository _briefingRepository =
      widget.briefingRepository ?? BriefingRepository.create();
  int _briefingRefresh = 0;

  DateTime _scheduleDay = DateTime.now();
  int _request = 0;
  List<CalendarSlotModel> _weekSlots = [];
  List<FocusSlotItem> _focusSlots = [];
  bool _slotsLoading = true;
  String? _slotsError;

  final ScrollController _scrollController = ScrollController();
  Timer? _tickTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusSessionController().changes.addListener(_loadAllData);
    CalendarChanges.instance.addListener(_loadAllData);
    _loadAllData();
  }

  @override
  void dispose() {
    FocusSessionController().changes.removeListener(_loadAllData);
    CalendarChanges.instance.removeListener(_loadAllData);
    WidgetsBinding.instance.removeObserver(this);
    _tickTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadAllData();
  }

  void _startTicker() {
    _tickTimer?.cancel();
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    var nextTick = midnight.millisecondsSinceEpoch;
    for (final slot in _focusSlots) {
      for (final edge in [slot.startMs, slot.endMs]) {
        if (edge > now.millisecondsSinceEpoch && edge < nextTick)
          nextTick = edge;
      }
    }
    _tickTimer = Timer(
      Duration(milliseconds: nextTick - now.millisecondsSinceEpoch),
      () {
        final time = DateTime.now();
        if (!DateUtils.isSameDay(_scheduleDay, time)) {
          _loadAllData();
          return;
        }
        setState(
          () => _focusSlots = _repository.withUpNext(
            _focusSlots,
            time.millisecondsSinceEpoch,
          ),
        );
        _startTicker();
      },
    );
  }

  Future<void> _loadAllData() async {
    final request = ++_request;
    setState(() {
      _scheduleDay = DateTime.now();
      _briefingRefresh++; // the AI Focus card reloads too
      _slotsLoading = true;
      _slotsError = null;
    });

    try {
      final day = _scheduleDay;
      final rawSlots = await _repository.getWeekSlots(day);
      if (!mounted || request != _request) return;
      final start = DateUtils.dateOnly(day);
      final end = DateTime(day.year, day.month, day.day + 1);
      final today = rawSlots
          .where((s) => s.start.isBefore(end) && s.end.isAfter(start))
          .toList();
      final focusSlots = _repository.mapToFocusSlots(today, DateTime.now());

      setState(() {
        _weekSlots = rawSlots;
        _focusSlots = focusSlots;
        _slotsLoading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _slotsLoading = false;
        _focusSlots = [];
        _weekSlots = [];
        _slotsError = 'Unable to load today\'s schedule. Pull down to retry.';
      });
    } finally {
      if (mounted && request == _request) _startTicker();
    }
  }

  String _formatRemain(int remainMs) {
    if (remainMs <= 0) return '0m';
    final totalMin = (remainMs / 60000).ceil();
    final h = totalMin ~/ 60;
    final m = totalMin % 60;
    return h > 0 ? '${h}h ${m.toString().padLeft(2, '0')}' : '${m}m';
  }

  Future<void> _handleStartFocus(
    FocusSlotItem slot, {
    bool fromSheet = true,
  }) async {
    if (!slot.isDueAt(DateTime.now().millisecondsSinceEpoch)) {
      if (fromSheet) Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This focus block is outside its scheduled time.'),
        ),
      );
      return;
    }
    if (slot.groupTaskId != null) {
      if (fromSheet) Navigator.pop(context);
      await openGroupFocus(
        context,
        taskId: slot.groupTaskId!,
        subTaskId: slot.groupSubTaskId,
        scheduleSlotId: slot.id,
      );
      if (mounted) await _loadAllData();
      return;
    }
    final taskId = slot.taskId;
    if (taskId == null || taskId.isEmpty) return;
    final controller = FocusSessionController();
    final plannedMinutes = ((slot.endMs - slot.startMs) / 60000).round();

    if (controller.isRunning &&
        controller.currentSession?.scheduleSlotId == slot.id) {
      if (fromSheet) Navigator.pop(context);
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const FocusScreen()));
      return;
    }

    try {
      if (fromSheet) Navigator.pop(context);

      await openFocus(
        context,
        taskId: taskId,
        subTaskId: slot.subTaskId,
        scheduleSlotId: slot.id.isNotEmpty && !slot.id.startsWith('task_')
            ? slot.id
            : null,
        plannedDurationMinutes: plannedMinutes > 0 ? plannedMinutes : 30,
      );
      if (mounted) await _loadAllData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceAll('Exception: ', ''),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          backgroundColor: Theme.of(context).colorScheme.errorContainer,
        ),
      );
    }
  }

  void _showSlotDetails(FocusSlotItem slot) {
    showModalBottomSheet(
      isScrollControlled: true,
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.schedule,
                            size: 16,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${slot.start} - ${slot.end}',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      _buildStatusBadge(slot.status, null),
                    ],
                  ),
                  const SizedBox(height: 14),

                  Text(
                    slot.title,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),

                  Text(
                    slot.desc,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (slot.tags.isNotEmpty) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: slot.tags.map((t) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                            ),
                          ),
                          child: Text(
                            t.label,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                  ],

                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (slot.isDueAt(
                        DateTime.now().millisecondsSinceEpoch,
                      )) ...[
                        ElevatedButton.icon(
                          onPressed: () => _handleStartFocus(slot),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primary,
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .surface,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow, size: 20),
                          label: Text(
                            FocusSessionController().isRunning &&
                                    FocusSessionController()
                                            .currentSession
                                            ?.scheduleSlotId ==
                                        slot.id
                                ? 'In Progress (Open Timer)'
                                : 'Start Focus Session',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: Text(
                                'Close',
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          if (widget.onNavigateToSchedule != null) ...[
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  Navigator.pop(context);
                                  widget.onNavigateToSchedule!();
                                },
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: Text(
                                  'View in Schedule',
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final due = _slotsLoading
        ? <FocusSlotItem>[]
        : _focusSlots.where((slot) => slot.isDueAt(nowMs)).toList();
    final next = due.firstOrNull;
    final personalIds = due.map((s) => s.taskId).whereType<String>().toSet();
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          color: Theme.of(context).colorScheme.primary,
          backgroundColor: Theme.of(context).colorScheme.surface,
          onRefresh: _loadAllData,
          child: SingleChildScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListenableBuilder(
                  listenable: Listenable.merge([
                    FocusSessionController(),
                    GroupFocusTracker.instance,
                  ]),
                  builder: (context, _) {
                    final focus = FocusSessionController();
                    final group = GroupFocusTracker.instance.value;
                    if (focus.isRunning) {
                      final session = focus.currentSession;
                      return _focusCard(
                        'Personal session in progress',
                        session?.subTaskTitle ??
                            session?.taskTitle ??
                            'Focus session',
                        'Stop session',
                        () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => const FocusStopBottomSheet(),
                        ),
                      );
                    }
                    if (group != null) {
                      return _focusCard(
                        'Group session in progress',
                        group.subTaskTitle ?? group.taskTitle,
                        'Open timer to stop',
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const GroupWorkScreen(),
                          ),
                        ),
                      );
                    }
                    if (next != null) {
                      return _focusCard(
                        'Scheduled now · ${next.start} – ${next.end}',
                        next.title,
                        'Start focus',
                        () => _handleStartFocus(next, fromSheet: false),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
                _buildWeeklyDayStrip(),
                const SizedBox(height: 18),

                // 2b. AI FOCUS TODAY (W6-02): what to do first and why
                _buildTodayScheduleSection(),
                const SizedBox(height: 12),
                if (personalIds.isNotEmpty)
                  TodayBriefingCard(
                    taskIds: personalIds,
                    repository: _briefingRepository,
                    refreshKey: _briefingRefresh,
                  ),
                if (!_slotsLoading && _slotsError == null) ...[
                  if (personalIds.isNotEmpty) const SizedBox(height: 16),
                  UpcomingTasks(
                    slots: _repository.upcomingTasks(
                      _weekSlots,
                      DateTime.now(),
                    ),
                    onReturn: _loadAllData,
                  ),
                ],
                const SizedBox(height: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. HEADER
  // ===========================================================================
  Widget _focusCard(
    String label,
    String title,
    String action,
    VoidCallback onTap,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(onPressed: onTap, child: Text(action)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWeeklyDayStrip() {
    final now = DateTime.now();
    // Find Monday of current week
    final monday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));

    const dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(7, (index) {
          final date = monday.add(Duration(days: index));
          final isToday =
              date.year == now.year &&
              date.month == now.month &&
              date.day == now.day;

          return Column(
            children: [
              Text(
                dayLabels[index],
                style: TextStyle(
                  color: isToday
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: isToday ? FontWeight.bold : FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isToday
                      ? Theme.of(context).colorScheme.primary
                      : Colors.transparent,
                  shape: BoxShape.circle,
                  border: isToday
                      ? null
                      : Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant
                              .withValues(alpha: 0.5),
                        ),
                ),
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    color: isToday
                        ? Theme.of(context).colorScheme.onPrimary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildTodayScheduleSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(child: DashboardSectionTitle("Today's Schedule")),
            if (widget.onNavigateToSchedule != null)
              InkWell(
                onTap: widget.onNavigateToSchedule,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    'Weekly Schedule →',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        if (_slotsLoading)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 36),
            alignment: Alignment.center,
            child: CircularProgressIndicator(
              color: Theme.of(context).colorScheme.primary,
              strokeWidth: 2,
            ),
          )
        else if (_slotsError != null)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(context).colorScheme.error
                    .withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.error_outline,
                  color: Theme.of(context).colorScheme.error,
                  size: 26,
                ),
                const SizedBox(height: 8),
                Text(
                  _slotsError!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _loadAllData,
                  child: Text(
                    'Retry',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (_focusSlots.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.event_available,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 34,
                ),
                const SizedBox(height: 10),
                Text(
                  'No focus blocks scheduled for today.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  'Let AI propose an optimal schedule according to your deadlines.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant
                        .withValues(alpha: 0.8),
                    fontSize: 11.5,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (widget.onNavigateToSchedule != null) ...[
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: widget.onNavigateToSchedule,
                    icon: const Icon(
                      Icons.calendar_month,
                      size: 15,
                      color: Colors.white,
                    ),
                    label: const Text(
                      'Go to Schedule',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _focusSlots.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final slot = _focusSlots[index];
              return _buildFocusSlotCard(slot);
            },
          ),
      ],
    );
  }

  Widget _buildFocusSlotCard(FocusSlotItem slot) {
    final isRunning = slot.status == 'running';
    final isNext = slot.status == 'next';
    final isDone = slot.status == 'done';

    final remainMs = slot.endMs - slot.nowMs;
    final remainLabel = isRunning ? _formatRemain(remainMs) : null;

    Color borderColor = Theme.of(context).colorScheme.outlineVariant;
    if (isRunning) borderColor = Theme.of(context).colorScheme.primary;
    if (isNext)
      borderColor = Theme.of(context).colorScheme.primary
          .withValues(alpha: 0.6);

    return InkWell(
      onTap: () => _showSlotDetails(slot),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: isRunning ? 1.5 : 1),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: isRunning
                      ? Theme.of(context).colorScheme.primary
                      : (isNext
                            ? Theme.of(context).colorScheme.primary
                            : Colors.transparent),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(12),
                    bottomLeft: Radius.circular(12),
                  ),
                ),
              ),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      slot.start,
                      style: TextStyle(
                        color: isRunning || isNext
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      slot.end,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),

              VerticalDivider(
                color: Theme.of(context).colorScheme.outlineVariant,
                width: 1,
              ),

              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (slot.tags.isNotEmpty) ...[
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: slot.tags.map((t) {
                            Color bg = Theme.of(context).colorScheme.surface;
                            Color textCol = Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant;
                            if (t.tone == 'primary') {
                              bg = Theme.of(context).colorScheme.primary
                                  .withValues(alpha: 0.15);
                              textCol = Theme.of(context).colorScheme.primary;
                            } else if (t.tone == 'success') {
                              bg = Theme.of(context).colorScheme.primary
                                  .withValues(alpha: 0.15);
                              textCol = Theme.of(context).colorScheme.primary;
                            } else if (t.tone == 'warning') {
                              bg = Theme.of(context).colorScheme.tertiary
                                  .withValues(alpha: 0.15);
                              textCol = Theme.of(context).colorScheme.tertiary;
                            }
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                t.label,
                                style: TextStyle(
                                  color: textCol,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 6),
                      ],

                      Text(
                        slot.title,
                        style: TextStyle(
                          color: isDone
                              ? Theme.of(context).colorScheme.onSurfaceVariant
                              : Theme.of(context).colorScheme.onSurface,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          decoration: isDone
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      const SizedBox(height: 3),

                      Text(
                        slot.desc,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    slot.isDueAt(slot.nowMs) && !isRunning
                        ? const Text('Due now')
                        : _buildStatusBadge(slot.status, remainLabel),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status, String? remainLabel) {
    if (['late', 'closed', 'deferred'].contains(status))
      return Text(
        switch (status) {
          'closed' => 'Closed',
          'deferred' => 'Deferred',
          _ => 'Late',
        },
        style: TextStyle(
          color: status == 'late'
              ? Theme.of(context).colorScheme.error
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    if (status == 'done') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle,
            size: 14,
            color: Theme.of(context).colorScheme.primary,
          ),
          SizedBox(width: 4),
          Text(
            'Done',
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      );
    } else if (status == 'running') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
          ),
        ),
        child: Column(
          children: [
            Text(
              'In Progress',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (remainLabel != null)
              Text(
                '$remainLabel left',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary
                      .withValues(alpha: 0.8),
                  fontSize: 9,
                ),
              ),
          ],
        ),
      );
    } else if (status == 'next') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
          ),
        ),
        child: Text(
          'Up Next',
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    } else {
      return Icon(
        Icons.chevron_right,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        size: 18,
      );
    }
  }
}
