import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metanoia_mobile/features/schedule/data/schedule_repository.dart';
import 'package:metanoia_mobile/features/schedule/models/schedule_models.dart';
import 'package:metanoia_mobile/features/schedule/screens/ai_proposal_sheet.dart';

class _Schedule extends Fake implements ScheduleRepository {
  final attempts = <String>[];
  bool conflict = true;

  @override
  Future<void> approveProposal(String proposalId) async {
    attempts.add(proposalId);
    if (conflict) throw Exception('Time overlaps with Team review.');
  }
}

void main() {
  testWidgets(
    'overlap keeps the proposal open and a confirmed approval closes it',
    (tester) async {
      final repo = _Schedule();
      var approved = 0;
      final proposal = AiProposalResponse.fromJson({
        'proposal_id': 'proposal-4',
        'slots': [
          {
            'task_title': 'Prepare brief',
            'start': '2026-11-27T08:00:00Z',
            'end': '2026-11-27T08:30:00Z',
          },
        ],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Review'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => AiProposalSheet(
                    repository: repo,
                    proposal: proposal,
                    onApproved: () => approved++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve schedule (1)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Team review'), findsOneWidget);
      expect(approved, 0);
      repo.conflict = false;
      await tester.tap(find.text('Approve schedule (1)'));
      await tester.pumpAndSettle();
      expect(approved, 1);
      expect(repo.attempts, ['proposal-4', 'proposal-4']);
      expect(find.text('Prepare brief'), findsNothing);
    },
  );
}
