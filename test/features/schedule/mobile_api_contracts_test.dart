import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metanoia_mobile/core/network/api_client.dart';
import 'package:metanoia_mobile/features/auth/models/auth_response.dart';
import 'package:metanoia_mobile/features/dashboard/models/dashboard_models.dart';
import 'package:metanoia_mobile/features/notifications/models/notification_models.dart';
import 'package:metanoia_mobile/features/onboarding/models/onboarding_model.dart';

void main() {
  test(
    'older login responses and refreshes are treated as returning users',
    () {
      expect(AuthResponse.fromJson({}).isNewUser, false);
      expect(AuthResponse.fromJson({'isNewUser': true}).isNewUser, true);
    },
  );

  test('onboarding sends required preferences with no domains selected', () {
    final request = OnboardingRequest(
      timeZone: 'Asia/Ho_Chi_Minh',
      defaultBufferMinutes: 0,
      reminderLeadMinutes: 120,
      workDayStart: '08:00:00',
      workDayEnd: '17:00:00',
      worksOnWeekend: false,
      domainIds: [],
      productiveHours: [],
      overrunLevel: 'Sometimes',
    );
    expect(request.toJson(), {
      'timeZone': 'Asia/Ho_Chi_Minh',
      'defaultBufferMinutes': 0,
      'reminderLeadMinutes': 120,
      'workDayStart': '08:00:00',
      'workDayEnd': '17:00:00',
      'worksOnWeekend': false,
      'domainIds': [],
      'productiveHours': [],
    });
  });

  test('group calendar slots and read notifications retain group identity', () {
    final slot = CalendarSlotModel.fromJson({
      'id': 's',
      'taskId': null,
      'groupTaskId': 'g',
      'groupSubTaskId': 'sub',
      'groupName': 'Design',
    });
    expect(slot.taskId, isNull);
    expect(slot.groupTaskId, 'g');
    expect(slot.groupSubTaskId, 'sub');
    expect(
      NotificationItem.fromJson({'groupTaskId': 'g'})
          .copyWith(isRead: true)
          .groupTaskId,
      'g',
    );
  });

  test('manual slot and AI proposal conflicts identify the existing task', () {
    for (final overlap in [
      {'taskTitle': 'Team review'},
      {
        'taskTitle': 'Draft',
        'with': {'taskTitle': 'Team review'},
      },
    ]) {
      final req = RequestOptions(path: '/api/schedule');
      final error = DioException.badResponse(
        statusCode: 409,
        requestOptions: req,
        response: Response(
          requestOptions: req,
          statusCode: 409,
          data: {
            'code': 'SLOT_OVERLAP',
            'details': {
              'overlaps': [overlap],
            },
          },
        ),
      );
      expect(ApiClient.extractErrorMessage(error), contains('Team review'));
    }
  });
}
