import '../data/group_repository.dart';
import '../logic/group_focus_tracker.dart';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';

typedef GroupAssignment = ({
  String taskId,
  String? subTaskId,
  String title,
  String group,
  String status,
});
typedef GroupSlot = ({
  String taskId,
  String? subTaskId,
  String slotId,
  String title,
});

class GroupWorkScreen extends StatefulWidget {
  final GroupSlot? slot;
  final Dio? client;
  const GroupWorkScreen({super.key, this.slot, this.client});

  @override
  State<GroupWorkScreen> createState() => _GroupWorkScreenState();
}

class _GroupWorkScreenState extends State<GroupWorkScreen> {
  late final _api = widget.client ?? ApiClient().dio;
  late final _repo = GroupRepository(_api, _api);
  late var _work = _load();
  bool _saving = false;

  Future<({List<GroupAssignment> assignments, Map? current})> _load() async {
    final results = await Future.wait([
      _api.get('/api/my-group-tasks'),
      _api.get('/api/group-focus/current'),
    ]);
    final work = results.first.data as Map;
    final assignments = <GroupAssignment>[
      for (final key in ['tasks', 'subTasks'])
        for (final row in work[key] as List)
          (
            taskId: row['taskId'] as String,
            subTaskId: row['subTaskId'] as String?,
            title: row['title'] as String,
            group: row['groupName'] as String,
            status: row['status'] as String,
          ),
    ];
    return (
      assignments: assignments,
      current: results.last.statusCode == 204
          ? null
          : results.last.data as Map?,
    );
  }

  Future<void> _refresh() async {
    final work = _load();
    setState(() {
      _work = work;
    });
    try {
      await work;
    } catch (_) {
      /* Displayed by FutureBuilder. */
    }
  }

  Future<void> _submit(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiClient.extractErrorMessage(error))),
        );
    } finally {
      await GroupFocusTracker.instance.refresh();
      if (mounted) await _refresh();
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _stop(String id) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Pause work'),
              onTap: () => Navigator.pop(sheet, 'Interrupted'),
            ),
            ListTile(
              title: const Text('Mark work complete'),
              onTap: () => Navigator.pop(sheet, 'Completed'),
            ),
          ],
        ),
      ),
    );
    if (reason != null && mounted)
      await _submit(
        () => _repo.stopFocus(id, completed: reason == 'Completed'),
      );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My group work')),
    body: FutureBuilder(
      future: _work,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: _refresh,
              child: const Text('Could not load group work. Retry'),
            ),
          );
        }
        final work = snapshot.requireData;
        final running = work.current;
        final slot = widget.slot;
        final parentsWithSubtasks = {
          for (final a in work.assignments)
            if (a.subTaskId != null) a.taskId,
        };
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (running != null)
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: Text(running['subTaskTitle'] ?? running['taskTitle']),
                  subtitle: Text('In progress · ${running['groupName']}'),
                  trailing: IconButton(
                    tooltip: 'Stop session',
                    icon: const Icon(Icons.stop_circle_outlined),
                    onPressed: _saving
                        ? null
                        : () => _stop(running['sessionId']),
                  ),
                ),
              if (slot != null &&
                  running == null &&
                  work.assignments.any(
                    (a) =>
                        a.taskId == slot.taskId &&
                        (a.subTaskId == null ||
                            a.subTaskId == slot.subTaskId) &&
                        !['Done', 'Skipped'].contains(a.status),
                  ))
                FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: Text('Start scheduled work · ${slot.title}'),
                  onPressed: _saving
                      ? null
                      : () => _submit(
                          () => _repo.startSlotFocus(
                            slot.taskId,
                            subTaskId: slot.subTaskId,
                            scheduleSlotId: slot.slotId,
                          ),
                        ),
                ),
              if (work.assignments.isEmpty)
                const ListTile(title: Text('No group work assigned to you.')),
              for (final a in work.assignments)
                ListTile(
                  title: Text(a.title),
                  subtitle: Text('${a.group} · ${a.status}'),
                  leading: Icon(
                    a.subTaskId == null
                        ? Icons.assignment_outlined
                        : Icons.subdirectory_arrow_right,
                  ),
                  trailing:
                      running != null ||
                          ['Done', 'Skipped'].contains(a.status) ||
                          (a.subTaskId == null &&
                              parentsWithSubtasks.contains(a.taskId)) ||
                          slot != null
                      ? null
                      : IconButton(
                          tooltip: 'Start focus',
                          icon: const Icon(Icons.play_arrow),
                          onPressed: _saving
                              ? null
                              : () => _submit(
                                  () => _repo.startFocus(
                                    a.taskId,
                                    subTaskId: a.subTaskId,
                                  ),
                                ),
                        ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
