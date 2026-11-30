import '../../projects/data/project_repository.dart';

import 'package:flutter/material.dart';

import '../logic/focus_session_controller.dart';
import '../models/focus_models.dart';

class FocusStopBottomSheet extends StatefulWidget {
  final VoidCallback? onStopped;

  const FocusStopBottomSheet({super.key, this.onStopped});

  @override
  State<FocusStopBottomSheet> createState() => _FocusStopBottomSheetState();
}

class _FocusStopBottomSheetState extends State<FocusStopBottomSheet> {
  final FocusSessionController _controller = FocusSessionController();
  FocusStopReason _selectedReason = FocusStopReason.completed;
  final TextEditingController _noteController = TextEditingController();
  bool _isSubmitting = false;
  String? _error;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _handleStop() async {
    if ((_selectedReason == FocusStopReason.blocked ||
            _selectedReason == FocusStopReason.other) &&
        _noteController.text.trim().isEmpty) {
      setState(() => _error = 'Enter a note for this stop reason.');
      return;
    }
    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final taskId = _controller.currentSession?.taskId;
      final subTaskId = _controller.subTaskId;
      final response = await _controller.stopSession(
        stopReason: _selectedReason,
        note: _noteController.text.trim().isNotEmpty
            ? _noteController.text.trim()
            : null,
      );

      if (!mounted) return;
      if (response != null &&
          _selectedReason == FocusStopReason.completed &&
          taskId != null &&
          subTaskId == null) {
        final repo = ProjectRepository();
        try {
          final task = await repo.getTask(taskId);
          if (mounted &&
              task.status == 'InProgress' &&
              (await repo.getSubTasks(taskId, strict: true)).isEmpty &&
              mounted) {
            final done = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Mark this task complete?'),
                content: Text(task.title),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Keep in progress'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Complete task'),
                  ),
                ],
              ),
            );
            if (done == true) {
              await repo.updateTaskStatus(task, 'Done', task.domainId ?? '');
              _controller.workChanged();
            }
          }
        } catch (e) {
          if (mounted)
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Session saved. Task update: $e')),
            );
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onStopped?.call();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          content: Row(
            children: [
              Icon(
                Icons.check_circle,
                color: Theme.of(context).colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  response == null
                      ? 'Session already stopped.'
                      : 'Focus session saved (+${response.sessionMinutes}m). Total task time: ${response.taskTotalMinutes}m',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _controller.currentSession?.taskTitle ?? 'Focus Session';

    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 1,
          ),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Stop Focus Session',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _controller.formattedElapsed,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Courier',
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),

            Text(
              'Why are you stopping?',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),

            // Reason Options
            _buildReasonTile(
              reason: FocusStopReason.completed,
              title: 'Completed',
              subtitle: 'Task / milestone goals achieved',
              icon: Icons.check_circle_outline,
              accentColor: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 8),
            _buildReasonTile(
              reason: FocusStopReason.interrupted,
              title: 'Take a Break / Paused',
              subtitle: 'Will resume working later',
              icon: Icons.pause_circle_outline,
              accentColor: Theme.of(context).colorScheme.tertiary,
            ),
            const SizedBox(height: 8),
            _buildReasonTile(
              reason: FocusStopReason.blocked,
              title: 'Blocked',
              subtitle: 'Waiting on client, dependency, or issue',
              icon: Icons.report_problem_outlined,
              accentColor: Theme.of(context).colorScheme.tertiary,
            ),
            const SizedBox(height: 8),
            _buildReasonTile(
              reason: FocusStopReason.other,
              title: 'Other',
              subtitle: 'Shifted priorities or ended early',
              icon: Icons.more_horiz,
              accentColor: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),

            // Note Field
            TextField(
              controller: _noteController,
              maxLines: 2,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 13,
              ),
              decoration: InputDecoration(
                hintText: 'Note (required for Blocked or Other)',
                hintStyle: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],

            const SizedBox(height: 20),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _handleStop,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: _isSubmitting
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Theme.of(context).colorScheme.error,
                            ),
                          )
                        : const Text(
                            'Stop & Save Session',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReasonTile({
    required FocusStopReason reason,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
  }) {
    final isSelected = _selectedReason == reason;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        setState(() {
          _selectedReason = reason;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withOpacity(0.08)
              : Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? accentColor
                : Theme.of(context).colorScheme.outlineVariant,
            width: isSelected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected
                  ? accentColor
                  : Theme.of(context).colorScheme.onSurfaceVariant,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isSelected
                          ? Theme.of(context).colorScheme.onSurface
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w500,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Radio<FocusStopReason>(
              value: reason,
              groupValue: _selectedReason,
              activeColor: accentColor,
              onChanged: (val) {
                if (val != null) setState(() => _selectedReason = val);
              },
            ),
          ],
        ),
      ),
    );
  }
}
