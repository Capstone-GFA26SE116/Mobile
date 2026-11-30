import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metanoia_mobile/core/services/storage_service.dart';
import 'package:metanoia_mobile/core/theme/theme_controller.dart';
import 'package:metanoia_mobile/features/focus/data/focus_repository.dart';
import 'package:metanoia_mobile/features/focus/logic/focus_session_controller.dart';
import 'package:metanoia_mobile/features/focus/models/focus_models.dart';
import 'package:metanoia_mobile/features/focus/widgets/focus_stop_bottom_sheet.dart';
import 'package:metanoia_mobile/features/schedule/models/slot_appearance.dart';

class _Storage extends Fake implements StorageService {
  final values = <String, String>{};
  @override
  Future<String?> getCustomValue(String key) async => values[key];
  @override
  Future<void> saveCustomValue(String key, String value) async {
    values[key] = value;
  }
}

class _Focus extends Fake implements FocusRepository {
  @override
  Future<FocusCurrentResponse?> getCurrentSession() async =>
      FocusCurrentResponse.fromJson({
        'sessionId': 'session',
        'taskId': 'task',
        'elapsedSeconds': 37,
      });
  @override
  Future<List<Map<String, dynamic>>> getTaskSessions(String id) async => [
    {'sessionId': 'old', 'state': 'Stopped', 'subTaskId': 'old-sub'},
    {'sessionId': 'session', 'state': 'Running', 'subTaskId': 'current-sub'},
  ];
  @override
  Future<String?> subtaskTitle(String task, String sub) async => 'Draft';
}

void main() {
  test('theme preference survives a new controller', () async {
    final storage = _Storage();
    await ThemeController(storage).select(ThemeMode.dark);
    final restored = ThemeController(storage);
    await restored.restore();
    expect(restored.mode, ThemeMode.dark);
  });
  test('restores the running subtask and the server elapsed time', () async {
    final controller = FocusSessionController.withDependencies(
      _Focus(),
      _Storage(),
    );
    addTearDown(controller.dispose);
    await controller.refreshCurrentSession();
    expect(controller.subTaskId, 'current-sub');
    expect(controller.subTaskTitle, 'Draft');
    expect(controller.elapsedSeconds, 37);
  });
  test('calendar distinguishes completed, deferred and overdue slots', () {
    final end = DateTime(2026, 10, 20);
    final now = end.add(const Duration(minutes: 1));
    expect(slotAppearance('Done', end, now), SlotAppearance.done);
    expect(slotAppearance('Approved', end, now), SlotAppearance.late);
    expect(slotAppearance('InProgress', end, now), SlotAppearance.running);
    expect(slotAppearance('Proposed', end, now), SlotAppearance.deferred);
  });
  for (final reason in ['Other', 'Blocked']) {
    testWidgets('requires a note for $reason', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: FocusStopBottomSheet())),
      );
      await tester.ensureVisible(find.text(reason));
      await tester.tap(find.text(reason));
      await tester.pump();
      await tester.ensureVisible(find.text('Stop & Save Session'));
      await tester.tap(find.text('Stop & Save Session'));
      await tester.pump();
      expect(find.text('Enter a note for this stop reason.'), findsOneWidget);
    });
  }
}
