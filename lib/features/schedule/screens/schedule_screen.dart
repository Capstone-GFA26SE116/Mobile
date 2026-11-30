import '../models/slot_appearance.dart';
import '../../../core/network/api_client.dart';
import 'slot_work_details.dart';
import '../../projects/data/project_repository.dart';
import '../../projects/screens/project_detail_screen.dart';
import '../data/reshuffle_repository.dart';
import '../../focus/widgets/start_focus.dart';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../dashboard/models/dashboard_models.dart';
import '../../focus/logic/focus_session_controller.dart';
import '../../focus/screens/focus_screen.dart';
import '../data/overrun_repository.dart';
import '../data/schedule_repository.dart';
import '../models/schedule_models.dart';
import 'ai_proposal_sheet.dart';
import 'overrun_sheet.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, this.repository});
  final ScheduleRepository? repository;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  late final ScheduleRepository _repository =
      widget.repository ?? ScheduleRepository();

  String _viewMode = 'week'; // 'week' | 'month'

  DateTime _anchorDate = DateTime.now();
  DateTime _selectedDate = DateTime.now();

  List<CalendarSlotModel> _allSlots = [];
  ScheduleRange? _range;

  bool _isLoading = true;
  bool _calendarFailed = false;
  bool _isProposing = false;
  bool _isSyncing = false;

  static const List<String> _weekdayLabels = [
    'MON',
    'TUE',
    'WED',
    'THU',
    'FRI',
    'SAT',
    'SUN',
  ];
  static const List<String> _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  void dispose() {
    FocusSessionController().changes.removeListener(_loadSchedule);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    FocusSessionController().changes.addListener(_loadSchedule);
    _loadSchedule();
  }

  DateTime _startOfWeek(DateTime d) {
    final day = d.weekday; // Mon=1, Sun=7
    return DateTime(d.year, d.month, d.day).subtract(Duration(days: day - 1));
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  (DateTime, DateTime) _getRange() {
    if (_viewMode == 'month') {
      final firstDayOfMonth = DateTime(_anchorDate.year, _anchorDate.month, 1);
      final lastDayOfMonth = DateTime(
        _anchorDate.year,
        _anchorDate.month + 1,
        0,
        23,
        59,
        59,
      );
      final start = _startOfWeek(firstDayOfMonth);
      final end = _startOfWeek(lastDayOfMonth)
          .add(const Duration(days: 6, hours: 23, minutes: 59, seconds: 59));
      return (start, end);
    } else {
      final start = _startOfWeek(_anchorDate);
      final end = start.add(
        const Duration(days: 6, hours: 23, minutes: 59, seconds: 59),
      );
      return (start, end);
    }
  }

  String _getPeriodLabel() {
    if (_viewMode == 'month') {
      return '${_monthNames[_anchorDate.month - 1]} ${_anchorDate.year}';
    } else {
      final start = _startOfWeek(_anchorDate);
      final end = start.add(const Duration(days: 6));
      if (start.month == end.month) {
        return '${start.day} – ${end.day} ${_monthNames[start.month - 1]} ${start.year}';
      }
      return '${start.day} ${_monthNames[start.month - 1].substring(0, 3)} – ${end.day} ${_monthNames[end.month - 1].substring(0, 3)} ${end.year}';
    }
  }

  int _requestNumber = 0;
  Future<void> _loadSchedule() async {
    final request = ++_requestNumber;
    setState(() => _isLoading = true);
    final (from, to) = _getRange();

    try {
      final slots = await _repository.getCalendarRange(from, to);
      if (mounted && request == _requestNumber) {
        setState(() {
          _calendarFailed = false;
          _range = slots;
          _allSlots = slots.slots;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted && request == _requestNumber)
        setState(() {
          _isLoading = false;
          _calendarFailed = true;
          _range = null;
          _allSlots = [];
        });
    }
  }

  void _goPrev() {
    setState(() {
      if (_viewMode == 'month') {
        _anchorDate = DateTime(_anchorDate.year, _anchorDate.month - 1, 1);
        _selectedDate = _anchorDate;
      } else {
        _anchorDate = _anchorDate.subtract(const Duration(days: 7));
        _selectedDate = _anchorDate;
      }
    });
    _loadSchedule();
  }

  void _goNext() {
    setState(() {
      if (_viewMode == 'month') {
        _anchorDate = DateTime(_anchorDate.year, _anchorDate.month + 1, 1);
        _selectedDate = _anchorDate;
      } else {
        _anchorDate = _anchorDate.add(const Duration(days: 7));
        _selectedDate = _anchorDate;
      }
    });
    _loadSchedule();
  }

  List<CalendarSlotModel> get _filteredSlots => _allSlots;

  List<CalendarSlotModel> _getSlotsForDay(DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    return _filteredSlots
        .where(
          (s) =>
              _isSameDay(s.start, day) ||
              (s.start.isBefore(end) && s.end.isAfter(start)),
        )
        .toList();
  }

  double _getScheduledHoursForDay(DateTime day) {
    final daySlots = _getSlotsForDay(day);
    double total = 0.0;
    for (final s in daySlots) {
      if (s.isAllDay) {
        total += 1.0;
      } else {
        final diff = s.end.difference(s.start).inMinutes;
        total += (diff / 60.0);
      }
    }
    return total;
  }

  Color _slotColor(CalendarSlotModel slot) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (slotAppearance(slot.status, slot.end, DateTime.now())) {
      SlotAppearance.done =>
        dark ? Colors.green.shade300 : Colors.green.shade800,
      SlotAppearance.running => Theme.of(context).colorScheme.primary,
      SlotAppearance.late => Theme.of(context).colorScheme.error,
      SlotAppearance.upcoming =>
        dark ? Colors.blue.shade300 : Colors.blue.shade800,
      SlotAppearance.deferred =>
        dark ? Colors.amber.shade300 : Colors.amber.shade900,
      SlotAppearance.closed => Theme.of(context).colorScheme.onSurfaceVariant,
    };
  }

  Color _getProjectAccentColor(String? projectName) {
    if (projectName == null || projectName.isEmpty)
      return Theme.of(context).colorScheme.primary;
    final hash = projectName.hashCode.abs();
    final colors = [
      Theme.of(context).colorScheme.primary, // Electric Green
      AppColors.toneMeeting, // Sky Blue
      AppColors.toneReading, // Purple
      AppColors.toneReading, // Pink
      Theme.of(context).colorScheme.tertiary, // Amber
      Theme.of(context).colorScheme.primary, // Emerald
    ];
    return colors[hash % colors.length];
  }

  Future<void> _handleProposeAi() async {
    setState(() => _isProposing = true);
    try {
      final pending = await _repository.getPendingProposal();
      if (!mounted) return;
      final proposal = pending != null && pending.slots.isNotEmpty
          ? pending
          : await _repository.proposeSchedule(language: 'en');

      if (!mounted) return;
      _showProposalSheet(proposal);
    } catch (e) {
      if (!mounted) return;
      final errorMsg = e.toString().replaceAll('Exception: ', '');
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          title: Row(
            children: [
              Icon(
                Icons.auto_awesome,
                color: Theme.of(context).colorScheme.primary,
              ),
              SizedBox(width: 8),
              Text(
                'AI Schedule Notice',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: Text(
            errorMsg,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
              ),
              child: Text(
                'Got it',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => _isProposing = false);
    }
  }

  void _showProposalSheet(AiProposalResponse proposal) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AiProposalSheet(
        proposal: proposal,
        onApproved: () {
          _loadSchedule();
        },
      ),
    );
  }

  Future<void> _handleSyncGoogle() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    try {
      final msg = await _repository.syncGoogleCalendar();
      if (!mounted) return;
      await _loadSchedule();
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  Icons.check_circle,
                  color: Theme.of(context).colorScheme.primary,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    msg,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  Icons.error_outline,
                  color: Theme.of(context).colorScheme.error,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    e.toString().replaceAll('Exception: ', ''),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: Theme.of(context).colorScheme.error),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _handleCancelSlot(CalendarSlotModel slot) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        title: Text(
          'Cancel Scheduled Slot',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        content: Text(
          'Cancel this scheduled focus block for "${(slot.subTaskTitle != null && slot.subTaskTitle!.isNotEmpty) ? slot.subTaskTitle : slot.title}"?\n\nNote: This only cancels the time slot on your calendar. Your task in Projects remains untouched and will NOT be deleted.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 13,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Keep Slot',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(
              'Cancel Slot',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _repository.cancelSlot(slot.id);
        _loadSchedule();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Scheduled slot cancelled. Task remains in Projects.',
              ),
              backgroundColor: Theme.of(context).colorScheme.primary,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceAll('Exception: ', '')),
              backgroundColor: Theme.of(context).colorScheme.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  /// FR-16b: a Flexible slot that already started and is still on the calendar.
  static const Set<String> _runningStatuses = {
    'Approved',
    'Due',
    'InProgress',
    'Overrun',
  };

  bool _canAskForMoreTime(CalendarSlotModel slot) =>
      slot.taskId != null &&
      slot.groupTaskId == null &&
      slot.source.toLowerCase() == 'slot' &&
      slot.id.isNotEmpty &&
      !slot.id.startsWith('task_') &&
      !slot.id.startsWith('deadline_') &&
      (slot.taskType ?? 'Flexible') != 'Fixed' &&
      _runningStatuses.contains(slot.status) &&
      DateTime.now().isAfter(slot.start);

  Future<void> _handleStartFocus(CalendarSlotModel slot) async {
    if (slot.groupTaskId != null) {
      Navigator.pop(context);
      await openGroupFocus(
        context,
        taskId: slot.groupTaskId!,
        subTaskId: slot.groupSubTaskId,
        scheduleSlotId: slot.id,
      );
      if (mounted) await _loadSchedule();
      return;
    }
    final taskId = slot.taskId;
    if (taskId == null || taskId.isEmpty) return;
    final controller = FocusSessionController();
    final durMinutes = slot.end.difference(slot.start).inMinutes;

    if (controller.isRunning &&
        controller.currentSession?.scheduleSlotId == slot.id) {
      Navigator.pop(context);
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const FocusScreen()));
      return;
    }

    try {
      Navigator.pop(context);

      await openFocus(
        context,
        taskId: taskId,
        subTaskId: slot.subTaskId,
        scheduleSlotId: slot.id.isNotEmpty && !slot.id.startsWith('task_')
            ? slot.id
            : null,
        plannedDurationMinutes: durMinutes > 0 ? durMinutes : 30,
      );
      if (mounted) await _loadSchedule();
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

  Future<void> _handleNeedMoreTime(CalendarSlotModel slot) async {
    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OverrunSheet(
        slotId: slot.id,
        slotTitle: (slot.subTaskTitle != null && slot.subTaskTitle!.isNotEmpty)
            ? slot.subTaskTitle!
            : slot.title,
        repository: OverrunRepository.create(),
      ),
    );
    if (applied == true) _loadSchedule();
  }

  Future<void> _openProject(CalendarSlotModel slot) async {
    try {
      final repo = ProjectRepository();
      final id =
          slot.projectId ??
          _range?.tasks[slot.taskId]?.projectId ??
          (await repo.getTask(slot.taskId!)).projectId;
      final project = _range?.projects[id] ?? await repo.getProject(id);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProjectDetailScreen(project: project),
        ),
      );
      if (mounted) await _loadSchedule();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this project.')),
        );
    }
  }

  String _clock(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  String _when(CalendarSlotModel slot, {bool withDate = false}) {
    final date = MaterialLocalizations.of(context).formatShortDate;
    final start = slot.start;
    final prefix = withDate ? '${date(start)} · ' : '';
    if (slot.isAllDay) return '${prefix}All day';
    final endDate = _isSameDay(start, slot.end) ? '' : '${date(slot.end)} ';
    return '$prefix${_clock(start)} – $endDate${_clock(slot.end)}';
  }

  void _showEventDetailSheet(CalendarSlotModel slot) {
    final durMinutes = slot.end.difference(slot.start).inMinutes;
    final durString = slot.isAllDay
        ? 'All day'
        : (durMinutes >= 60
              ? '${(durMinutes / 60.0).toStringAsFixed(1)}h'
              : '${durMinutes}m');
    final details = loadSlotWorkDetails(slot, _range, _repository);
    final deadline = slot.taskDeadline ?? _range?.tasks[slot.taskId]?.deadline;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FutureBuilder<List<WorkField>>(
        future: details,
        builder: (_, snapshot) {
          if (!snapshot.hasData)
            return const Material(
              child: SafeArea(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(
                    heightFactor: 1,
                    child: CircularProgressIndicator(),
                  ),
                ),
              ),
            );
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(
                top: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
            child: SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          margin: const EdgeInsets.only(top: 6, right: 10),
                          decoration: BoxDecoration(
                            color: _slotColor(slot),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (slot.subTaskTitle != null &&
                                  slot.subTaskTitle!.isNotEmpty) ...[
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary
                                            .withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        'SUBTASK',
                                        style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  slot.subTaskTitle!,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    height: 1.3,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.assignment_outlined,
                                      size: 13,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        'Task: ${slot.title}',
                                        style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                          fontSize: 13,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ] else ...[
                                Text(
                                  slot.title,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _slotColor(slot).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: _slotColor(slot).withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            slot.status ?? slot.source,
                            style: TextStyle(
                              color: _slotColor(slot),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Divider(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      height: 1,
                    ),
                    const SizedBox(height: 16),

                    if (slot.groupName != null)
                      _buildDetailRow(
                        Icons.groups_outlined,
                        'Group',
                        slot.groupName!,
                      ),
                    if (slot.projectName?.isNotEmpty == true)
                      InkWell(
                        onTap: slot.projectId == null && slot.taskId == null
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                _openProject(slot);
                              },
                        child: _buildDetailRow(
                          Icons.folder_outlined,
                          'Project',
                          slot.projectName!,
                          link: true,
                        ),
                      ),
                    if (slot.clientName != null && slot.clientName!.isNotEmpty)
                      _buildDetailRow(
                        Icons.business,
                        'Client',
                        slot.clientName!,
                      ),

                    for (final field in snapshot.requireData)
                      _buildDetailRow(field.icon, field.label, field.value),
                    _buildDetailRow(
                      Icons.schedule,
                      'Scheduled for',
                      _when(slot, withDate: true),
                    ),
                    if (deadline != null)
                      _buildDetailRow(
                        Icons.flag_outlined,
                        'Due at',
                        '${MaterialLocalizations.of(context).formatShortDate(deadline)} · ${_clock(deadline)}',
                      ),
                    if (!slot.isAllDay)
                      _buildDetailRow(Icons.timelapse, 'Duration', durString),
                    _buildDetailRow(
                      Icons.category_outlined,
                      'Source / Type',
                      '${slot.source} · ${slot.taskType ?? 'Flexible'}',
                    ),
                    if (slot.domainName != null && slot.domainName!.isNotEmpty)
                      _buildDetailRow(
                        Icons.label_outline,
                        'Domain',
                        slot.domainName!,
                      ),
                    if (slot.explanation != null &&
                        slot.explanation!.isNotEmpty)
                      _buildDetailRow(
                        Icons.auto_awesome,
                        'AI Explanation',
                        slot.explanation!,
                      ),
                    if (slot.isManualOverride)
                      _buildDetailRow(
                        Icons.touch_app,
                        'Override',
                        'Manually scheduled by user',
                      ),

                    if (slot.source.toLowerCase() == 'slot' &&
                        (slot.taskId != null || slot.groupTaskId != null) &&
                        ![
                          'done',
                          'skipped',
                        ].contains(slot.taskStatus?.toLowerCase()) &&
                        ![
                          'done',
                          'skipped',
                          'cancelled',
                          'proposed',
                        ].contains(slot.status?.toLowerCase())) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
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
                          onPressed: () => _handleStartFocus(slot),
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
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ],

                    if (slot.source.toLowerCase() == 'slot' &&
                        slot.taskId != null &&
                        [
                          'Approved',
                          'Due',
                          'Missed',
                          'Postponed',
                        ].contains(slot.status))
                      TextButton.icon(
                        icon: const Icon(Icons.edit_calendar),
                        label: const Text('Move slot'),
                        onPressed: () async {
                          final now = DateTime.now();
                          final date = await showDatePicker(
                            context: ctx,
                            initialDate: slot.start.isBefore(now)
                                ? now
                                : slot.start,
                            firstDate: DateTime(now.year, now.month, now.day),
                            lastDate: DateTime(now.year + 10),
                          );
                          if (date == null || !ctx.mounted) return;
                          final time = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay.fromDateTime(slot.start),
                          );
                          if (time == null || !ctx.mounted) return;
                          final start = DateTime(
                            date.year,
                            date.month,
                            date.day,
                            time.hour,
                            time.minute,
                          );
                          try {
                            await ReshuffleRepository.create().moveSlot(
                              slot.id,
                              start,
                              start.add(slot.end.difference(slot.start)),
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) await _loadSchedule();
                          } catch (e) {
                            if (mounted)
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ApiClient.extractErrorMessage(e),
                                  ),
                                ),
                              );
                          }
                        },
                      ),
                    if (_canAskForMoreTime(slot)) ...[
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.15),
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .primary,
                            side: BorderSide(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _handleNeedMoreTime(slot);
                          },
                          icon: const Icon(Icons.more_time, size: 18),
                          label: const Text(
                            'Need more time',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(
                              'Close',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                        if (slot.groupTaskId == null &&
                            slot.source.toLowerCase() == 'slot' &&
                            slot.id.isNotEmpty &&
                            !slot.id.startsWith('task_') &&
                            !slot.id.startsWith('deadline_')) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Theme.of(context)
                                    .colorScheme
                                    .errorContainer,
                                foregroundColor: Theme.of(context)
                                    .colorScheme
                                    .error,
                                side: BorderSide(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(ctx);
                                _handleCancelSlot(slot);
                              },
                              icon: const Icon(Icons.event_busy, size: 16),
                              label: const Text(
                                'Cancel Scheduled Slot',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDetailRow(
    IconData icon,
    String label,
    String value, {
    bool link = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 16,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                decoration: link ? TextDecoration.underline : null,
                color: link
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (from, to) = _getRange();
    final startMonday = _startOfWeek(_anchorDate);
    final weekDays = List.generate(
      7,
      (i) => startMonday.add(Duration(days: i)),
    );

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        title: Text(
          'Schedule',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 18,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: InkWell(
              onTap: _isSyncing ? null : _handleSyncGoogle,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _isSyncing
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _isSyncing
                        ? SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          )
                        : Icon(
                            Icons.sync,
                            color: Theme.of(context).colorScheme.primary,
                            size: 14,
                          ),
                    const SizedBox(width: 5),
                    Text(
                      _isSyncing ? 'Syncing...' : 'Sync Calendar',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'AI Schedule',
            onPressed: _isProposing ? null : _handleProposeAi,
            icon: _isProposing
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Navigator Row: < > + Period Label + View Mode Selector (Week/Month)
            _buildTimelineNavigator(),
            const SizedBox(height: 6),

            // Main Calendar View: Week or Month (strictly unobstructed full calendar)
            Expanded(
              child: _isLoading
                  ? Center(
                      child: CircularProgressIndicator(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    )
                  : _calendarFailed
                  ? Center(
                      child: TextButton.icon(
                        onPressed: _loadSchedule,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Could not load the calendar. Retry'),
                      ),
                    )
                  : RefreshIndicator(
                      color: Theme.of(context).colorScheme.primary,
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      onRefresh: _loadSchedule,
                      child: _viewMode == 'week'
                          ? _buildWeekView(weekDays)
                          : _buildMonthView(from, to),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineNavigator() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          Row(
            children: [
              // Prev button
              InkWell(
                onTap: _goPrev,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: Icon(
                    Icons.chevron_left,
                    color: Theme.of(context).colorScheme.onSurface,
                    size: 18,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Next button
              InkWell(
                onTap: _goNext,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: Icon(
                    Icons.chevron_right,
                    color: Theme.of(context).colorScheme.onSurface,
                    size: 18,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Period label
              Expanded(
                child: Text(
                  _getPeriodLabel(),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // View Mode Tabs: Week | Month
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                padding: const EdgeInsets.all(2),
                child: Row(
                  children: [
                    _buildViewTab('week', 'Week'),
                    _buildViewTab('month', 'Month'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildViewTab(String mode, String label) {
    final active = _viewMode == mode;
    return InkWell(
      onTap: () {
        if (_viewMode != mode) {
          setState(() {
            _viewMode = mode;
          });
          _loadSchedule();
        }
      },
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? Theme.of(context).colorScheme.primary
              : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active
                ? Theme.of(context).colorScheme.surface
                : Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 11,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  // ===================== WEEK VIEW =====================
  Widget _buildWeekView(List<DateTime> weekDays) {
    final selectedDaySlots = _getSlotsForDay(_selectedDate);
    final selectedDayHours = _getScheduledHoursForDay(_selectedDate);

    return Column(
      children: [
        // 7-day horizontal strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(
              bottom: BorderSide(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
              ),
            ),
          ),
          child: Row(
            children: weekDays.map((d) {
              final isToday = _isSameDay(d, DateTime.now());
              final isSelected = _isSameDay(d, _selectedDate);
              final hours = _getScheduledHoursForDay(d);
              final daySlots = _getSlotsForDay(d);
              final hasEvents = daySlots.isNotEmpty;

              return Expanded(
                child: InkWell(
                  onTap: () => setState(() => _selectedDate = d),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                                .withValues(alpha: 0.12)
                          : isToday
                          ? Theme.of(context).colorScheme.surfaceContainerLow
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : isToday
                            ? Theme.of(context).colorScheme.primary
                                  .withValues(alpha: 0.5)
                            : Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _weekdayLabels[d.weekday - 1],
                          style: TextStyle(
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : isToday
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${d.day}',
                          style: TextStyle(
                            color: isSelected || isToday
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (daySlots.isNotEmpty)
                          Wrap(
                            spacing: 2,
                            children: [
                              for (final color
                                  in daySlots.map(_slotColor).toSet())
                                Container(
                                  width: 4,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                        if (hours > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              '${hours.toStringAsFixed(1)}h',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )
                        else if (hasEvents)
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                          )
                        else
                          const SizedBox(height: 12),
                        if (isToday) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Today',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontSize: 8,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        // Day Agenda / Timeline Section
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              // Day Header
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${_weekdayLabels[_selectedDate.weekday - 1]}, ${_selectedDate.day} ${_monthNames[_selectedDate.month - 1]}',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_isSameDay(_selectedDate, DateTime.now())) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Today',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    '${selectedDaySlots.length} calendar events · ${selectedDayHours.toStringAsFixed(1)}h',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (selectedDaySlots.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 60),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.event_busy,
                          color: Theme.of(context).colorScheme.outlineVariant,
                          size: 40,
                        ),
                        SizedBox(height: 10),
                        Text(
                          'No tasks scheduled for this day',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...selectedDaySlots.map((slot) => _buildEventCard(slot)),
            ],
          ),
        ),
      ],
    );
  }

  // ===================== MONTH VIEW =====================
  Widget _buildMonthView(DateTime rangeStart, DateTime rangeEnd) {
    // Generate all days in the range
    final totalDays = rangeEnd.difference(rangeStart).inDays + 1;
    final allDays = List.generate(
      totalDays,
      (i) => rangeStart.add(Duration(days: i)),
    );
    final selectedSlots = _getSlotsForDay(_selectedDate);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Weekday Labels Row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                ),
              ),
            ),
            child: Row(
              children: _weekdayLabels.map((label) {
                return Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          // 7-Column Month Grid
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                childAspectRatio: 0.85,
              ),
              itemCount: allDays.length,
              itemBuilder: (ctx, idx) {
                final day = allDays[idx];
                final isCurrentMonth = day.month == _anchorDate.month;
                final isToday = _isSameDay(day, DateTime.now());
                final isSelected = _isSameDay(day, _selectedDate);
                final slots = _getSlotsForDay(day);

                return InkWell(
                  onTap: () => setState(() => _selectedDate = day),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Theme.of(context).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : isToday
                            ? Theme.of(context).colorScheme.primary
                                  .withValues(alpha: 0.6)
                            : Theme.of(context).colorScheme.outlineVariant,
                        width: isSelected || isToday ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${day.day}',
                                  style: TextStyle(
                                    color: !isCurrentMonth
                                        ? Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant
                                        : isToday
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                    fontSize: 11,
                                    fontWeight: isToday || isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                            if (slots.isNotEmpty)
                              CircleAvatar(
                                radius: 2,
                                backgroundColor: _slotColor(slots.first),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        // Event pills preview inside cell
                        Expanded(
                          child: slots.isEmpty
                              ? const SizedBox()
                              : ListView.builder(
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: slots.length > 2
                                      ? 2
                                      : slots.length,
                                  itemBuilder: (c, sIdx) {
                                    final s = slots[sIdx];
                                    return Container(
                                      margin: const EdgeInsets.only(top: 2),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 4,
                                            height: 4,
                                            decoration: BoxDecoration(
                                              color: _slotColor(s),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 2),
                                          Expanded(
                                            child: Text(
                                              (s.subTaskTitle != null &&
                                                      s
                                                          .subTaskTitle!
                                                          .isNotEmpty)
                                                  ? s.subTaskTitle!
                                                  : s.title,
                                              style: TextStyle(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                                fontSize: 8,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 8),

          // Selected Day Event Details underneath Month Grid
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              border: Border(
                top: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${_weekdayLabels[_selectedDate.weekday - 1]}, ${_selectedDate.day} ${_monthNames[_selectedDate.month - 1]} ${_selectedDate.year}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${selectedSlots.length} ${selectedSlots.length == 1 ? 'event' : 'events'}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (selectedSlots.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No tasks scheduled for this day',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  )
                else
                  ...selectedSlots.map((slot) => _buildEventCard(slot)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEventCard(CalendarSlotModel slot) {
    final isSubtask =
        slot.subTaskTitle != null && slot.subTaskTitle!.trim().isNotEmpty;
    final statusColor = _slotColor(slot);
    final projColor = _getProjectAccentColor(slot.projectName);

    final timeStr = _when(slot);
    final durMinutes = slot.end.difference(slot.start).inMinutes;
    final durString = slot.isAllDay
        ? ''
        : (durMinutes >= 60
              ? '${(durMinutes / 60.0).toStringAsFixed(1)}h'
              : '${durMinutes}m');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          width: slot.status == "InProgress" ? 2 : 1,
          color: slot.status == "InProgress"
              ? statusColor
              : Theme.of(context).colorScheme.surfaceContainerHigh,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _showEventDetailSheet(slot),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Status Indicator Dot or Icon
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 5, right: 10),
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Subtask or Main Task Header
                      if (isSubtask) ...[
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: Text(
                                'SUBTASK',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                slot.subTaskTitle!,
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              Icons.assignment_outlined,
                              size: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Task: ${slot.title}',
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontSize: 11,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                slot.title,
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 6),

                      // Meta Badges (Project, Client, Time, Status)
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          // Time & Duration
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.access_time,
                                size: 11,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                timeStr,
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontSize: 10.5,
                                ),
                              ),
                              if (durString.isNotEmpty) ...[
                                Text(
                                  ' · ',
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  durString,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ],
                          ),

                          // Project Tag
                          if (slot.projectName != null &&
                              slot.projectName!.isNotEmpty)
                            InkWell(
                              onTap:
                                  slot.projectId == null && slot.taskId == null
                                  ? null
                                  : () => _openProject(slot),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: projColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: projColor.withValues(alpha: 0.3),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  slot.projectName!,
                                  style: TextStyle(
                                    color: projColor,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          // Client Tag
                          if (slot.clientName != null &&
                              slot.clientName!.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                slot.clientName!,
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontSize: 9,
                                ),
                              ),
                            ),

                          // Status Tag
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              switch (slotAppearance(
                                slot.status,
                                slot.end,
                                DateTime.now(),
                              )) {
                                SlotAppearance.done => '✓ Done',
                                SlotAppearance.running => 'In progress',
                                SlotAppearance.late => 'Late',
                                _ => slot.status ?? slot.source,
                              },
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
