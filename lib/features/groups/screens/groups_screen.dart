import 'package:flutter/material.dart';

import '../data/group_repository.dart';
import '../models/group_models.dart';
import '../widgets/group_widgets.dart';
import 'group_detail_screen.dart';
import 'group_task_screen.dart';

/// "Groups" tab: invitations to answer, the group work given to me, and my groups.
/// Creating and editing groups stays on the Web (plans/work-group.md decision #1).
class GroupsScreen extends StatefulWidget {
  final GroupRepository? repository;

  const GroupsScreen({super.key, this.repository});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  late final GroupRepository _repo =
      widget.repository ?? GroupRepository.create();
  List<GroupSummary> _groups = const [];
  List<GroupInvitation> _invitations = const [];
  List<MyGroupWork> _myWork = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  int _groupRequest = 0, _inviteRequest = 0;
  bool _inboxLoading = true;
  String? _inboxError;
  final _answering = <String>{};

  Future<void> _load() async {
    await Future.wait([_loadMembership(), _loadInbox()]);
  }

  Future<void> _loadInbox() async {
    final request = ++_inviteRequest;
    setState(() {
      _inboxLoading = true;
      _inboxError = null;
    });
    try {
      final invitations = await _repo.invitations();
      if (mounted && request == _inviteRequest)
        setState(() => _invitations = invitations);
    } on GroupException catch (e) {
      if (mounted && request == _inviteRequest)
        setState(() => _inboxError = e.message);
    } finally {
      if (mounted && request == _inviteRequest)
        setState(() => _inboxLoading = false);
    }
  }

  Future<void> _loadMembership() async {
    final request = ++_groupRequest;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([_repo.groups(), _repo.myWork()]);
      if (!mounted || request != _groupRequest) return;
      setState(() {
        _groups = (results[0] as List<GroupSummary>)
            .where((g) => !g.isArchived)
            .toList();
        _myWork = (results[1] as List<MyGroupWork>)
            .where((w) => isOpenStatus(w.status))
            .toList();
      });
    } on GroupException catch (e) {
      if (mounted && request == _groupRequest)
        setState(() => _error = e.message);
    } finally {
      if (mounted && request == _groupRequest) setState(() => _loading = false);
    }
  }

  Future<void> _answer(GroupInvitation inv, bool accept) async {
    if (_answering.contains(inv.id)) return;
    setState(() => _answering.add(inv.id));
    try {
      GroupSummary? joined;
      if (accept) {
        joined = await _repo.acceptInvitation(inv.id);
      } else {
        await _repo.declineInvitation(inv.id);
      }
      if (!mounted) return;
      setState(() {
        _invitations = _invitations.where((i) => i.id != inv.id).toList();
        if (joined != null)
          _groups = [joined, ..._groups.where((g) => g.id != joined!.id)];
      });
      showMessage(
        context,
        accept ? 'You joined ${inv.groupName}.' : 'Invitation declined.',
      );
      await _load();
    } on GroupException catch (e) {
      if (!mounted) return;
      showMessage(context, e.message);
      await _loadInbox();
    } finally {
      if (mounted) setState(() => _answering.remove(inv.id));
    }
  }

  Widget _inbox() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.mark_email_unread_outlined,
                color: colors.primary,
                size: 21,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Group invitations',
                  style: TextStyle(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh invitations',
                onPressed: _inboxLoading ? null : _loadInbox,
                icon: const Icon(Icons.refresh, size: 18),
              ),
            ],
          ),
          if (_inboxLoading) const LinearProgressIndicator(minHeight: 2),
          if (_inboxError != null)
            Text(_inboxError!, style: TextStyle(color: colors.error))
          else if (!_inboxLoading && _invitations.isEmpty)
            Text(
              'No pending invitations',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          for (final inv in _invitations) ...[
            Divider(color: colors.outlineVariant),
            Text(
              inv.groupName,
              style: TextStyle(
                color: colors.onSurface,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              [
                inv.role,
                if (inv.invitedByName?.isNotEmpty == true)
                  'Invited by ${inv.invitedByName}',
                if (inv.expiresAt != null)
                  'Expires ${shortDate(inv.expiresAt)}',
              ].join(' · '),
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: _answering.contains(inv.id)
                      ? null
                      : () => _answer(inv, false),
                  child: const Text('Decline'),
                ),
                FilledButton(
                  onPressed: _answering.contains(inv.id)
                      ? null
                      : () => _answer(inv, true),
                  child: const Text('Accept'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: RefreshIndicator(
        color: Theme.of(context).colorScheme.primary,
        onRefresh: _load,
        child: _body(),
      ),
    );
  }

  Widget _body() {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _inbox(),
        const SectionTitle('My groups'),
        if (_loading && _groups.isEmpty)
          const Center(child: CircularProgressIndicator())
        else if (_error != null)
          GroupCard(
            child: Column(
              children: [
                Text(_error!),
                TextButton(
                  onPressed: _loadMembership,
                  child: const Text('Try again'),
                ),
              ],
            ),
          )
        else if (_groups.isEmpty)
          GroupCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 23,
                    backgroundColor: colors.primaryContainer,
                    child: Icon(
                      Icons.groups_outlined,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'No groups yet',
                          style: TextStyle(
                            color: colors.onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Accept an invitation to join your first group.',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (final g in _groups)
          GroupCard(
            onTap: () => _open(GroupDetailScreen(group: g, repository: _repo)),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .surfaceContainerLow,
                  child: Icon(
                    Icons.groups_outlined,
                    size: 20,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.name,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${g.memberCount} members${g.deadline == null ? '' : ' · due ${shortDate(g.deadline)}'}',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                RoleChip(g.myRole),
                Icon(
                  Icons.chevron_right,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        if (_groups.isNotEmpty || _myWork.isNotEmpty)
          const SectionTitle('My group work'),
        if (_groups.isNotEmpty && _myWork.isEmpty)
          const EmptyNote('No tasks assigned to you.'),
        for (final w in _myWork)
          GroupCard(
            onTap: () =>
                _open(GroupTaskScreen(taskId: w.taskId, repository: _repo)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        w.title,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          w.groupName ?? '',
                          if (w.deadline != null)
                            'due ${shortDate(w.deadline)}',
                        ].where((x) => x.isNotEmpty).join(' · '),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip(w.status),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load();
  }
}
