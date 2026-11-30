import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metanoia_mobile/features/groups/screens/group_work_screen.dart';

void main() {
  testWidgets(
    'opens a scheduled group subtask, starts and pauses its session',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = Dio();
      final posts = <RequestOptions>[];
      bool running = false;
      client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            Object? data;
            var status = 200;
            if (request.path == '/api/my-group-tasks') {
              data = {
                'tasks': [],
                'subTasks': [
                  {
                    'taskId': 'task-a',
                    'subTaskId': 'step-b',
                    'title': 'Prepare notes',
                    'groupName': 'Design',
                    'status': 'ToDo',
                  },
                ],
              };
            } else if (request.path == '/api/group-focus/current') {
              if (running) {
                data = {
                  'sessionId': 'session-c',
                  'taskTitle': 'Plan',
                  'subTaskTitle': 'Prepare notes',
                  'groupName': 'Design',
                };
              } else {
                status = 204;
              }
            } else if (request.method == 'POST') {
              posts.add(request);
              running = request.path.endsWith('/start');
              if (running) data = {'sessionId': 'session-c'};
            } else {
              fail('Unexpected request ${request.path}');
            }
            handler.resolve(
              Response(requestOptions: request, statusCode: status, data: data),
            );
          },
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: GroupWorkScreen(
            client: client,
            slot: (
              taskId: 'task-a',
              subTaskId: 'step-b',
              slotId: 'slot-d',
              title: 'Prepare notes',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Start scheduled work'));
      await tester.pumpAndSettle();
      expect(posts.single.path, '/api/group-tasks/task-a/focus/start');
      expect(posts.single.data, {
        'subTaskId': 'step-b',
        'scheduleSlotId': 'slot-d',
      });
      await tester.tap(find.byTooltip('Stop session'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pause work'));
      await tester.pumpAndSettle();
      expect(posts.last.path, '/api/group-focus/session-c/stop');
      expect(posts.last.data, {'stopReason': 'Interrupted'});
      expect(find.byTooltip('Stop session'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
