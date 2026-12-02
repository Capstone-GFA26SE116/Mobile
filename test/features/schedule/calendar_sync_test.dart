import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:metanoia_mobile/features/dashboard/models/dashboard_models.dart';
import 'package:metanoia_mobile/features/projects/models/project_models.dart';
import 'package:metanoia_mobile/features/schedule/screens/schedule_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metanoia_mobile/core/network/api_client.dart';
import 'package:metanoia_mobile/features/schedule/data/schedule_repository.dart';

class _SyncClient implements ApiClient {
  @override
  Dio dio = Dio();

  _SyncClient(Object body, {int status = 200}) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.method, 'POST');
          expect(options.path, '/api/google-calendar/sync');
          expect(options.queryParameters, isEmpty);
          final response = Response<Object>(
            requestOptions: options,
            data: body,
            statusCode: status,
          );
          if (status == 200) {
            handler.resolve(response);
          } else {
            handler.reject(
              DioException.badResponse(
                statusCode: status,
                requestOptions: options,
                response: response,
              ),
            );
          }
        },
      ),
    );
  }
}

class _DisconnectedCalendar extends ScheduleRepository {
  int attempts = 0;
  @override
  Future<String> syncGoogleCalendar() async {
    attempts++;
    throw const CalendarConnectionRequired(reconnect: true);
  }

  @override
  Future<ScheduleRange> getCalendarRange(DateTime from, DateTime to) async => (
    slots: <CalendarSlotModel>[],
    deadlinesIncomplete: false,
    tasks: <String, TaskModel>{},
    projects: <String, ProjectModel>{},
    milestones: <String, String>{},
  );
}

void main() {
  testWidgets(
    'expired permission opens reconnection and cancel leaves the calendar available',
    (tester) async {
      final repo = _DisconnectedCalendar();
      await tester.pumpWidget(
        MaterialApp(home: ScheduleScreen(repository: repo)),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('AI Schedule'), findsNothing);
      await tester.tap(find.text('Sync Calendar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Continue to Google'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Sync Calendar'), findsOneWidget);
      expect(repo.attempts, 1);
    },
  );
  Future<String> sync(Map<String, Object> body, {int status = 200}) =>
      ScheduleRepository(apiClient: _SyncClient(body, status: status))
          .syncGoogleCalendar();

  test(
    'identifies missing and revoked calendar consent from the backend',
    () async {
      for (final code in [
        'GOOGLE_RECONNECT_REQUIRED',
        'GOOGLE_CALENDAR_NOT_CONNECTED',
      ]) {
        await expectLater(
          sync({
            'code': code,
            'message': 'Calendar permission required',
          }, status: 409),
          throwsA(
            isA<CalendarConnectionRequired>().having(
              (e) => e.reconnect,
              'reconnect',
              code == 'GOOGLE_RECONNECT_REQUIRED',
            ),
          ),
        );
      }
      await expectLater(
        sync({'message': 'Chưa kết nối Google Calendar.'}, status: 400),
        throwsA(isA<CalendarConnectionRequired>()),
      );
    },
  );
  test('reports the backend pull counters', () async {
    expect(
      await sync({'added': 2, 'updated': 3, 'cancelled': 1}),
      'Google Calendar: 2 added, 3 updated, 1 cancelled.',
    );
    expect(
      await sync({'added': 0, 'updated': 0, 'cancelled': 0}),
      'Google Calendar is up to date.',
    );
  });

  test('invalid responses and backend errors do not report success', () async {
    await expectLater(sync({'syncedEventsCount': 1}), throwsFormatException);
    await expectLater(
      sync({'message': 'Reconnect Google Calendar'}, status: 400),
      throwsA(
        predicate((e) => e.toString().contains('Reconnect Google Calendar')),
      ),
    );
  });
}
