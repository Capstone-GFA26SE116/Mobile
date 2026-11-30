import '../../groups/logic/group_focus_tracker.dart';

import 'package:flutter/material.dart';

import '../data/focus_repository.dart';
import '../../groups/screens/group_work_screen.dart';
import '../../groups/data/group_repository.dart';
import '../logic/focus_session_controller.dart';
import '../models/focus_models.dart';
import '../screens/focus_screen.dart';

Future<void> openFocus(
  BuildContext context, {
  required String taskId,
  String? subTaskId,
  String? scheduleSlotId,
  int? plannedDurationMinutes,
}) async {
  final controller = FocusSessionController();
  if (controller.isLoading) return;
  try {
    final result = await controller.startSession(
      taskId: taskId,
      subTaskId: subTaskId,
      scheduleSlotId: scheduleSlotId,
      plannedDurationMinutes: plannedDurationMinutes,
    );
    if (!context.mounted) return;
    if (result.warning == 'STARTED_VERY_EARLY') {
      final keep = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Start ${result.startedEarlyMinutes} minutes early?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Yes'),
            ),
          ],
        ),
      );
      if (keep == false &&
          controller.currentSession?.sessionId == result.sessionId) {
        await controller.stopSession(stopReason: FocusStopReason.interrupted);
        return;
      }
    }
  } on FocusConflictException {
    if (!controller.isRunning) {
      final group = await GroupRepository.create().currentFocus();
      if (group == null) rethrow;
      if (context.mounted)
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const GroupWorkScreen()),
        );
      return;
    }
  }
  if (context.mounted)
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const FocusScreen()),
    );
}

Future<void> openGroupFocus(
  BuildContext context, {
  required String taskId,
  String? subTaskId,
  required String scheduleSlotId,
}) async {
  final repo = GroupRepository.create();
  try {
    if (GroupFocusTracker.instance.value == null) {
      try {
        await repo.startSlotFocus(
          taskId,
          subTaskId: subTaskId,
          scheduleSlotId: scheduleSlotId,
        );
      } on GroupException catch (e) {
        if (e.code != 'FOCUS_SESSION_CONFLICT') rethrow;
        final controller = FocusSessionController();
        await controller.refreshCurrentSession();
        if (controller.isRunning && context.mounted) {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const FocusScreen()),
          );
          return;
        }
      }
    }
    await GroupFocusTracker.instance.refresh();
    if (context.mounted)
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const GroupWorkScreen()),
      );
  } catch (e) {
    if (context.mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
  }
}
