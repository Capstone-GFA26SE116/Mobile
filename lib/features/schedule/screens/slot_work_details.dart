import 'package:flutter/material.dart';

import '../../dashboard/models/dashboard_models.dart';
import '../../groups/data/group_repository.dart';
import '../../projects/data/project_repository.dart';
import '../data/schedule_repository.dart';

typedef WorkField = ({IconData icon, String label, String value});

Future<List<WorkField>> loadSlotWorkDetails(
  CalendarSlotModel slot,
  ScheduleRange? range,
  ScheduleRepository repository,
) async {
  final fields = <WorkField>[];
  void add(IconData icon, String label, String? value) {
    if (value != null && value.trim().isNotEmpty)
      fields.add((icon: icon, label: label, value: value));
  }

  final groupId = slot.groupTaskId;
  final taskId = slot.taskId;
  if (groupId == null && taskId == null) return fields;
  try {
    String? description;
    int? estimate;
    if (groupId != null) {
      final task = await GroupRepository.create().task(groupId);
      description = task.description;
      estimate = task.estimatedMinutes;
    } else {
      final repo = ProjectRepository();
      final task = range?.tasks[taskId] ?? await repo.getTask(taskId!);
      description = task.description;
      estimate = task.estimatedMinutes;
      final milestoneId = task.milestoneId;
      if (milestoneId != null) {
        String? name = range?.milestones[milestoneId];
        if (name == null) {
          try {
            name = (await repo.getMilestones(task.projectId))
                .where((m) => m.id == milestoneId)
                .firstOrNull
                ?.name;
          } catch (_) {
            name = 'Unavailable';
          }
        }
        add(Icons.flag_outlined, 'Milestone', name);
      }
    }
    add(Icons.timelapse, 'Estimate', estimate == null ? null : '$estimate min');
    add(Icons.notes, 'Description', description);
  } catch (_) {
    add(Icons.info_outline, 'Task details', 'Unavailable');
  }
  if (groupId != null || slot.source.toLowerCase() == 'slot') {
    try {
      final time = await repository.workTime(slot);
      final minutes = time?[groupId != null ? 'totalMinutes' : 'actualMinutes'];
      final planned = time?['plannedMinutes'];
      if (minutes != null)
        add(
          Icons.timer_outlined,
          'Time logged',
          planned == null ? '$minutes min' : '$minutes / $planned min',
        );
    } catch (_) {
      add(Icons.timer_outlined, 'Time logged', 'Unavailable');
    }
  }
  return fields;
}
