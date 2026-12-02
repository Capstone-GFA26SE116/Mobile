import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metanoia_mobile/core/network/api_client.dart';
import 'package:metanoia_mobile/features/schedule/data/schedule_repository.dart';
import 'package:metanoia_mobile/features/schedule/screens/schedule_screen.dart';

class _CalendarClient implements ApiClient {
  @override
  Dio dio = Dio();
  final requests = <String>[];
  _CalendarClient(
    DateTime deadline, {
    bool scheduled = true,
    bool fixed = false,
    DateTime? groupDue,
  }) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options.path);
          final Object body = switch (options.path) {
            '/api/calendar' => {
              'items': [
                for (final status in ['Proposed', 'Cancelled', 'Postponed'])
                  {
                    'source': 'Slot',
                    'id': status,
                    'taskId': 't',
                    'status': status,
                    'start': deadline.toIso8601String(),
                    'end': deadline
                        .add(const Duration(hours: 1))
                        .toIso8601String(),
                  },
                if (scheduled)
                  for (final hours in [2, 1])
                    {
                      'source': 'Slot',
                      'id': 'slot-$hours',
                      'taskId': 't',
                      'projectId': 'p',
                      'projectName': 'Design project',
                      'title': 'Wireframes',
                      'status': 'Approved',
                      'start': deadline
                          .subtract(Duration(hours: hours))
                          .toUtc()
                          .toIso8601String(),
                      'end': deadline
                          .subtract(Duration(hours: hours, minutes: -30))
                          .toUtc()
                          .toIso8601String(),
                      'taskDeadline': deadline.toUtc().toIso8601String(),
                    },
                {
                  'source': 'Google',
                  'id': 'g',
                  'title': 'Meeting',
                  'start': deadline.toUtc().toIso8601String(),
                  'end': deadline
                      .add(const Duration(minutes: 15))
                      .toUtc()
                      .toIso8601String(),
                },
              ],
            },
            '/api/focus/slot-2/time-summary' => {
              'actualMinutes': 0,
              'plannedMinutes': 30,
            },
            '/api/projects' => [
              {'id': 'p', 'name': 'Design project'},
            ],
            '/api/my-group-tasks' => {
              'tasks': [
                if (groupDue != null)
                  {
                    'taskId': 'g1',
                    'title': 'Group review',
                    'deadline': groupDue.toUtc().toIso8601String(),
                  },
              ],
              'subTasks': [],
            },
            '/api/projects/p' => {'id': 'p', 'name': 'Design project'},
            '/api/projects/p/tasks' => [
              {
                'id': 't',
                'projectId': 'p',
                'title': 'Wireframes',
                if (!fixed) 'deadline': deadline.toUtc().toIso8601String(),
                if (fixed) 'taskType': 'Fixed',
                'fixedStart': deadline.toIso8601String(),
                if (fixed) 'fixedEnd': deadline.add(const Duration(hours: 1)).toIso8601String(),
                'estimatedMinutes': 46,
                'milestoneId': 'm',
              },
            ],
            '/api/projects/p/milestones' => [
              {'id': 'm', 'name': 'Research'},
            ],
            _ => throw StateError(options.path),
          };
          handler.resolve(
            Response(requestOptions: options, statusCode: 200, data: body),
          );
        },
      ),
    );
  }
}

void main() {
  test('a fixed appointment appears even when it has no schedule slot', () async {
    final start = DateTime(2026, 12, 3, 7);
    final repo = ScheduleRepository(
      apiClient: _CalendarClient(start, scheduled: false, fixed: true),
    );
    final range = await repo.getCalendarRange(
      DateTime(2026, 12, 3), DateTime(2026, 12, 4),
    );
    final appointment = range.slots.single;
    expect(appointment.source, 'FixedTask');
    expect(appointment.start, start);
    expect(appointment.end, start.add(const Duration(hours: 1)));
  });

  test(
    'unscheduled task has one deadline marker with zero scheduled duration',
    () async {
      final day = DateTime(2026, 11, 20);
      final client = _CalendarClient(day, scheduled: false);
      final range = await ScheduleRepository(apiClient: client)
          .getCalendarRange(day, day.add(const Duration(days: 1)));
      final marker = range.slots.single;
      expect(marker.source, 'Deadline');
      expect(marker.start, day);
      expect(marker.end, day);
      expect(range.deadlinesIncomplete, isFalse);
    },
  );
  test('assigned group deadline appears and next-week personal deadline is excluded', () async {
    final start = DateTime(2026, 11, 16);
    final end = start.add(const Duration(days: 7));
    final client = _CalendarClient(end, scheduled: false, groupDue: start);
    final range = await ScheduleRepository(apiClient: client)
        .getCalendarRange(start, end);
    expect(range.slots.single.groupTaskId, 'g1');
    expect(range.slots.single.start, start);
  });
  testWidgets(
    'week and month show an unscheduled deadline with a manual focus action',
    (tester) async {
      final now = DateTime.now();
      final client = _CalendarClient(
        DateTime(now.year, now.month, now.day, 11, 10),
        scheduled: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ScheduleScreen(
            repository: ScheduleRepository(apiClient: client),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Start focus'), findsOneWidget);
      expect(find.text('Due 11:10'), findsOneWidget);
      expect(find.text('Meeting'), findsNothing);
      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(find.text('Due 11:10'), findsOneWidget);
      expect(find.text('Meeting'), findsNothing);
    },
  );
  testWidgets(
    'separate scheduled blocks and cached project details on a compact phone',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final today = DateTime.now();
      final client = _CalendarClient(
        DateTime(today.year, today.month, today.day, 16, 35),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ScheduleScreen(
            repository: ScheduleRepository(apiClient: client),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Review AI Plan'), findsNothing);
      expect(find.text('14:35 – 15:05'), findsOneWidget);
      expect(find.text('15:35 – 16:05'), findsOneWidget);
      expect(find.text('Due 16:35'), findsOneWidget);
      final requests = client.requests.length;
      await tester.ensureVisible(find.text('Wireframes').first);
      await tester.tap(find.text('Wireframes').first);
      await tester.pumpAndSettle();
      expect(find.text('Due at'), findsOneWidget);
      expect(find.text('Scheduled for'), findsOneWidget);
      expect(find.textContaining('· 14:35'), findsOneWidget);
      expect(find.text('Research'), findsOneWidget);
      expect(find.text('46 min'), findsOneWidget);
      expect(find.text('Time Range'), findsNothing);
      expect(client.requests.skip(requests), [
        '/api/focus/slot-2/time-summary',
      ]);
      expect(find.text('Design project').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(find.text('14:35 – 15:05'), findsOneWidget);
    },
  );
}
