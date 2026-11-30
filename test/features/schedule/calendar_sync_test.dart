import 'package:dio/dio.dart';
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

void main() {
  Future<String> sync(Map<String, Object> body, {int status = 200}) =>
      ScheduleRepository(apiClient: _SyncClient(body, status: status))
          .syncGoogleCalendar();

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
