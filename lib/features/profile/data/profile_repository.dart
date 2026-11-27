import 'package:dio/dio.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../models/profile_models.dart';

class ProfileRepository {
  final ApiClient _apiClient;
  final StorageService _storageService;

  ProfileRepository({ApiClient? apiClient, StorageService? storageService})
      : _apiClient = apiClient ?? ApiClient(),
        _storageService = storageService ?? StorageService();

  Future<ProfileModel> getProfile() async {
    try {
      final response = await _apiClient.dio.get(ApiEndpoints.me);
      if (response.statusCode == 200 && response.data != null) {
        return ProfileModel.fromJson(response.data as Map<String, dynamic>);
      }
    } on DioException catch (e) {
      throw Exception(ApiClient.extractErrorMessage(e));
    }
    throw Exception('Could not load profile.');
  }

  Future<bool> updateProfile(String fullName) async {
    try {
      final response = await _apiClient.dio.put(
        ApiEndpoints.meProfile,
        data: {'fullName': fullName},
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateSettings({
    required String timeZone,
    required String workDayStart,
    required String workDayEnd,
    required bool worksOnWeekend,
    required int defaultBufferMinutes,
    required int reminderLeadMinutes,
  }) async {
    try {
      final response = await _apiClient.dio.put(
        ApiEndpoints.meSettings,
        data: {
          'timeZone': timeZone,
          'workDayStart': workDayStart,
          'workDayEnd': workDayEnd,
          'worksOnWeekend': worksOnWeekend,
          'defaultBufferMinutes': defaultBufferMinutes,
          'reminderLeadMinutes': reminderLeadMinutes,
        },
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<void> disconnectGoogleCalendar() async {
    try {
      await _apiClient.dio.delete(ApiEndpoints.googleCalendarDisconnect);
    } on DioException catch (e) {
      final msg = ApiClient.extractErrorMessage(e);
      throw Exception('Failed to disconnect Google Calendar: $msg');
    }
  }

  Future<String?> getGoogleCalendarConnectUrl() async {
    try {
      final response = await _apiClient.dio.get(ApiEndpoints.googleCalendarConnect);
      if (response.statusCode == 200 && response.data != null) {
        return response.data['authorizationUrl'] as String?;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteAccount() async {
    try {
      await _apiClient.dio.delete(ApiEndpoints.me);
    } catch (_) {}
    await _storageService.clearTokens();
  }

  Future<void> logout() async {
    // W1-02: revoke the refresh token on the Backend; the local session is cleared either way.
    final refreshToken = await _storageService.getRefreshToken();
    if (refreshToken != null && !refreshToken.startsWith('demo_')) {
      try {
        await _apiClient.dio.post(
          ApiEndpoints.logout,
          data: {'refreshToken': refreshToken},
        );
      } catch (_) {}
    }
    await _storageService.clearTokens();
    try {
      await GoogleSignIn().signOut();
    } catch (_) {}
  }
}
