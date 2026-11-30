import 'package:flutter/material.dart';

import '../data/group_repository.dart';
import '../models/group_models.dart';
import '../widgets/group_widgets.dart';
import 'group_task_screen.dart';

/// One group: progress, its tasks, its members.
class GroupDetailScreen extends StatefulWidget {
  final GroupSummary group;
  final GroupRepository repository;

  const GroupDetailScreen({
    super.key,
    required this.group,
    required this.repository,
  });

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  List<GroupTask> _tasks = const [];
  List<GroupMember> _members = const [];
  GroupProgress? _progress;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = widget.repository, id = widget.group.id;
    try {
      final r = await Future.wait([
        repo.tasks(id),
        repo.members(id),
        repo.progress(id),
      ]);
      if (!mounted) return;
      setState(() {
        _tasks = r[0] as List<GroupTask>;
        _members = r[1] as List<GroupMember>;
        _progress = r[2] as GroupProgress;
        _error = null;
      });
    } on GroupException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        appBar: AppBar(
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
          title: Text(
            widget.group.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
          bottom: TabBar(
            indicatorColor: Theme.of(context).colorScheme.primary,
            labelColor: Theme.of(context).colorScheme.onSurface,
            unselectedLabelColor: Theme.of(context)
                .colorScheme
                .onSurfaceVariant,
            tabs: [
              Tab(text: 'Tasks (${_tasks.length})'),
              Tab(text: 'Members (${_members.length})'),
            ],
          ),
        ),
        body: _loading
            ? Center(
                child: CircularProgressIndicator(
                  color: Theme.of(context).colorScheme.primary,
                ),
              )
            : _error != null
            ? Center(child: EmptyNote(_error!))
            : TabBarView(children: [_taskList(), _memberList()]),
      ),
    );
  }

  Widget _progressCard() {
    final p = _progress;
    if (p == null) return const SizedBox.shrink();
    return GroupCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                '${p.completedPercent.round()}% done',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${p.remainingTasks} left · ${p.unassignedTasks} unassigned',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (p.completedPercent / 100).clamp(0, 1),
              minHeight: 6,
              color: Theme.of(context).colorScheme.primary,
              backgroundColor: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _taskList() => RefreshIndicator(
    color: Theme.of(context).colorScheme.primary,
    onRefresh: _load,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        _progressCard(),
        if (_tasks.isNotEmpty) const SectionTitle('Group tasks'),
        if (_tasks.isEmpty) const EmptyNote('No tasks in this group yet.'),
        for (final t in _tasks)
          GroupCard(
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => GroupTaskScreen(
                    taskId: t.id,
                    repository: widget.repository,
                    group: widget.group,
                    members: _members,
                  ),
                ),
              );
              if (mounted) _load();
            },
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.title,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          t.assigneeName ?? 'Unassigned',
                          if (t.hasSubTasks)
                            '${t.subTaskDoneCount}/${t.subTaskCount} parts',
                          if (t.deadline != null)
                            'due ${shortDate(t.deadline)}',
                        ].join(' · '),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip(t.status),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _memberList() => RefreshIndicator(
    onRefresh: _load,
    child: ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: _members.isEmpty ? 1 : _members.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        color: Theme.of(context).colorScheme.outlineVariant,
      ),
      itemBuilder: (context, index) {
        if (_members.isEmpty) return const EmptyNote('No members to display.');
        final member = _members[index];
        final colors = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: colors.surfaceContainerLow,
                foregroundColor: colors.primary,
                child: Text(
                  member.fullName
                          .trim()
                          .characters
                          .firstOrNull
                          ?.toUpperCase() ??
                      '–',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.fullName,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      member.email,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              RoleChip(member.role),
            ],
          ),
        );
      },
    ),
  );
}
