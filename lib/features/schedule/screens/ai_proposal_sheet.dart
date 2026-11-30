import 'package:flutter/material.dart';

import '../data/schedule_repository.dart';
import '../models/schedule_models.dart';

class AiProposalSheet extends StatefulWidget {
  final AiProposalResponse proposal;
  final VoidCallback onApproved;
  final ScheduleRepository? repository;

  const AiProposalSheet({
    super.key,
    required this.proposal,
    required this.onApproved,
    this.repository,
  });

  @override
  State<AiProposalSheet> createState() => _AiProposalSheetState();
}

class _AiProposalSheetState extends State<AiProposalSheet> {
  late final _repo = widget.repository ?? ScheduleRepository();
  bool _isApproving = false;
  String? _error;

  Future<void> _approve() async {
    final id = widget.proposal.proposalId;
    if (id == null || _isApproving) return;
    setState(() {
      _isApproving = true;
      _error = null;
    });
    try {
      await _repo.approveProposal(id);
      if (!mounted) return;
      widget.onApproved();
      Navigator.pop(context);
    } catch (error) {
      if (mounted)
        setState(
          () => _error = error.toString().replaceFirst('Exception: ', ''),
        );
    } finally {
      if (mounted) setState(() => _isApproving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final proposal = widget.proposal;
    final slots = proposal.slots
        .where((s) => s.status.toLowerCase() == 'proposed')
        .toList();
    final local = MaterialLocalizations.of(context);
    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: .8,
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Review schedule',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _isApproving
                          ? null
                          : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    children: [
                      if (proposal.explanation.isNotEmpty)
                        Text(proposal.explanation),
                      for (final warning in proposal.warnings)
                        ListTile(
                          leading: const Icon(Icons.info_outline),
                          title: Text(warning.message),
                        ),
                      for (final slot in slots)
                        ListTile(
                          title: Text(slot.taskTitle ?? 'Focus session'),
                          subtitle: Text(
                            '${local.formatShortDate(slot.start)} · ${TimeOfDay.fromDateTime(slot.start).format(context)} – ${TimeOfDay.fromDateTime(slot.end).format(context)}'
                            '${slot.explanation == null ? '' : '\n${slot.explanation}'}',
                          ),
                        ),
                    ],
                  ),
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton(
                  onPressed:
                      _isApproving ||
                          slots.isEmpty ||
                          proposal.proposalId == null
                      ? null
                      : _approve,
                  child: Text(
                    _isApproving
                        ? 'Approving…'
                        : 'Approve schedule (${slots.length})',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
