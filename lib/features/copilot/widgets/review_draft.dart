import 'package:flutter/material.dart';

import '../models/copilot_models.dart';

class ReviewDraft extends StatefulWidget {
  const ReviewDraft({super.key, required this.draft});
  final ProjectDraft draft;
  @override
  State<ReviewDraft> createState() => _DraftState();
}

class _DraftState extends State<ReviewDraft> {
  final form = GlobalKey<FormState>();
  late final milestones = [
    for (final m in widget.draft.milestones)
      <String, dynamic>{
        'key': m.key,
        'title': m.title,
        'deadline': m.deadline.isEmpty ? null : m.deadline,
        'tasks': [
          for (final t in m.tasks)
            <String, dynamic>{
              'key': t.key,
              'title': t.title,
              'domain_id': t.domain.id,
              'estimated_minutes': t.estimatedMinutes,
            },
        ],
      },
  ];
  Widget field(Map<String, dynamic> item, String label) => TextFormField(
    initialValue: item['title'],
    decoration: InputDecoration(labelText: label),
    validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a title' : null,
    onChanged: (v) => item['title'] = v.trim(),
  );
  void submit(bool schedule) {
    if (form.currentState!.validate())
      Navigator.pop(context, (schedule: schedule, milestones: milestones));
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 12,
      ),
      child: Form(
        key: form,
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              'Review project draft',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            for (final m in milestones) ...[
              field(m, 'Milestone'),
              for (final t in m['tasks'])
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: field(t, 'Task'),
                ),
            ],
            FilledButton(
              onPressed: () => submit(true),
              child: const Text('Apply & propose schedule'),
            ),
            TextButton(
              onPressed: () => submit(false),
              child: const Text('Apply project only'),
            ),
          ],
        ),
      ),
    ),
  );
}
