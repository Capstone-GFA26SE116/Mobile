import 'package:flutter/material.dart';

import '../../groups/data/group_repository.dart';
import '../../groups/screens/group_task_screen.dart';
import '../../projects/data/project_repository.dart';
import '../../projects/models/project_models.dart';
import '../../projects/screens/project_detail_screen.dart';
import '../models/dashboard_models.dart';
import 'dashboard_section_title.dart';

class UpcomingTasks extends StatelessWidget {
  const UpcomingTasks({super.key, required this.slots, required this.onReturn});

  final List<CalendarSlotModel> slots;
  final VoidCallback onReturn;

  Future<void> _open(BuildContext context, CalendarSlotModel slot) async {
    final groupOnly =
        slot.groupTaskId != null && slot.projectId?.isNotEmpty != true;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => groupOnly
            ? GroupTaskScreen(
                taskId: slot.groupTaskId!,
                repository: GroupRepository.create(),
              )
            : _UpcomingProject(slot: slot),
      ),
    );
    if (context.mounted) onReturn();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labels = MaterialLocalizations.of(context);
    final today = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DashboardSectionTitle('Upcoming tasks'),
        const SizedBox(height: 12),
        Material(
          color: theme.colorScheme.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: slots.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_outlined,
                        color: theme.colorScheme.onSurfaceVariant,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'No tasks scheduled in the next 7 days.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final (index, slot) in slots.indexed) ...[
                      if (index > 0)
                        Divider(
                          height: 1,
                          indent: 14,
                          endIndent: 14,
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                        ),
                        minVerticalPadding: 8,
                        title: Text(
                          slot.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          [
                            DateUtils.isSameDay(slot.start, today)
                                ? 'Today'
                                : labels.formatShortDate(slot.start),
                            TimeOfDay.fromDateTime(slot.start).format(context),
                            if ((slot.projectName ?? slot.groupName)
                                    ?.isNotEmpty ==
                                true)
                              slot.projectName ?? slot.groupName!,
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        onTap: () => _open(context, slot),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _UpcomingProject extends StatefulWidget {
  const _UpcomingProject({required this.slot});
  final CalendarSlotModel slot;
  @override
  State<_UpcomingProject> createState() => _UpcomingProjectState();
}

class _UpcomingProjectState extends State<_UpcomingProject> {
  late Future<ProjectModel> _project = _projectFor(widget.slot);
  Future<ProjectModel> _projectFor(CalendarSlotModel slot) async {
    final repo = ProjectRepository();
    final id = slot.projectId?.isNotEmpty == true
        ? slot.projectId!
        : (await repo.getTask(slot.taskId!)).projectId;
    return repo.getProject(id);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ProjectModel>(
    future: _project,
    builder: (context, snapshot) {
      if (snapshot.hasData)
        return ProjectDetailScreen(project: snapshot.requireData);
      return Scaffold(
        appBar: AppBar(title: const Text('Project details')),
        body: Center(
          child: snapshot.hasError
              ? TextButton(
                  onPressed: () =>
                      setState(() => _project = _projectFor(widget.slot)),
                  child: const Text('Could not load project. Retry'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}
