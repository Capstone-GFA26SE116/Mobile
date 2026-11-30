import 'package:flutter/material.dart';

import '../data/focus_repository.dart';
import '../models/focus_models.dart';

class PendingFocusReview extends StatefulWidget {
  const PendingFocusReview({super.key, required this.item, required this.repo});
  final FocusPendingConfirmationItem item;
  final FocusRepository repo;
  @override
  State<PendingFocusReview> createState() => _ReviewState();
}

class _ReviewState extends State<PendingFocusReview> {
  late String minutes = widget.item.durationMinutes.toString();
  bool saving = false;
  String? error;
  Future<void> submit(bool confirmed) async {
    final n = int.tryParse(minutes);
    if (confirmed && (n == null || n < 1 || n > 1440)) {
      setState(() => error = 'Enter 1–1440 minutes.');
      return;
    }
    setState(() => saving = true);
    try {
      await widget.repo.confirmSession(
        widget.item.sessionId,
        confirmed: confirmed,
        correctedMinutes: confirmed && n != widget.item.durationMinutes
            ? n
            : null,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted)
        setState(() {
          saving = false;
          error = e.toString();
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Review timed-out session'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.item.taskTitle),
        TextFormField(
          initialValue: minutes,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Actual minutes',
            errorText: error,
          ),
          onChanged: (v) => minutes = v,
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context, false),
        child: const Text('Later'),
      ),
      TextButton(
        onPressed: saving ? null : () => submit(false),
        child: const Text('Discard'),
      ),
      FilledButton(
        onPressed: saving ? null : () => submit(true),
        child: const Text('Confirm'),
      ),
    ],
  );
}
