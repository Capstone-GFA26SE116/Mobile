import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/token_refresher.dart';
import '../../../core/services/storage_service.dart';
import '../models/assistant_turn.dart';
import '../models/briefing.dart';

/// [quotaExceeded] is 429 and [noPlan] is 409 `no_active_plan` (FR-22 section 1).
enum AssistantErrorKind {
  unauthorized,
  quotaExceeded,
  noPlan,
  planLocked,
  network,
  timeout,
  aiUnavailable,
  server,
}

/// A failure the avatar reads aloud. There is no fake-data fallback (plan decision #7).
class AssistantException implements Exception {
  final AssistantErrorKind kind;

  const AssistantException(this.kind);

  String get message => switch (kind) {
    AssistantErrorKind.unauthorized =>
      'Phiên đăng nhập hết hạn, bạn đăng nhập lại nhé.',
    AssistantErrorKind.quotaExceeded =>
      // FR-22b: familiar questions are answered without using a call, so a 429 means
      // this sentence needed the LLM. Point to questions that still work.
      'Câu này cần dùng AI mà bạn đã hết lượt của kỳ này. Bạn thử hỏi kiểu “Hôm nay tôi nên làm gì?” hay “Chiều nay tôi có lịch gì?” nhé.',
    AssistantErrorKind.noPlan =>
      'Bạn chưa có gói dịch vụ đang dùng nên mình chưa trả lời được câu này.',
    AssistantErrorKind.planLocked =>
      'Gói hiện tại chưa có quyền dùng AI Assistant.',
    AssistantErrorKind.network =>
      'Mình chưa kết nối được máy chủ, thử lại sau nhé.',
    AssistantErrorKind.timeout =>
      'Máy chủ phản hồi quá lâu. Bạn thử gửi lại câu vừa rồi nhé.',
    AssistantErrorKind.aiUnavailable =>
      'AI đang tạm thời không phản hồi. Bạn thử lại sau nhé.',
    AssistantErrorKind.server =>
      'Máy chủ chưa xử lý được yêu cầu. Bạn thử lại sau nhé.',
  };

  @override
  String toString() => 'AssistantException($kind)';
}

/// Calls the AI service directly, with the same JWT header as `CopilotRepository`.
class AssistantRepository {
  final Dio _aiDio;
  final StorageService _storageService;

  /// [dio] is for tests (plan decision #9); without it a Dio pointed at the AI service is created.
  AssistantRepository({Dio? dio, StorageService? storageService})
    : _aiDio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: AppConfig.aiServiceUrl,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              headers: {'Accept': 'application/json'},
            ),
          ),
      _storageService = storageService ?? StorageService() {
    _aiDio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storageService.getAccessToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = token.startsWith('Bearer ')
                ? token
                : 'Bearer $token';
          }
          return handler.next(options);
        },
      ),
    );
    _aiDio.interceptors.add(RefreshOnUnauthorized(_aiDio));
  }

  Future<Briefing> getTodayBriefing() async {
    final Response<dynamic> response;
    try {
      response = await _aiDio.get(
        ApiEndpoints.aiBriefingToday,
        queryParameters: {'language': 'vi'},
      );
    } on DioException catch (e) {
      throw AssistantException(_kindOf(e));
    }

    final data = response.data;
    if (data is! Map<String, dynamic>) {
      throw const AssistantException(AssistantErrorKind.server);
    }
    try {
      return Briefing.fromJson(data);
    } on TypeError {
      throw const AssistantException(AssistantErrorKind.server);
    }
  }

  /// One assistant turn (FR-22). [history] is sent as is; the caller keeps it within the limits.
  /// [selectedId] answers the options of the previous `clarify` turn, sent with the same [text].
  Future<Turn> turn(
    String text,
    List<TurnHistoryEntry> history, {
    String? selectedId,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _aiDio.post(
        ApiEndpoints.aiAssistantTurn,
        // Allow time for the primary call and its configured fallback.
        options: Options(receiveTimeout: const Duration(seconds: 30)),
        data: {
          'text': text,
          'language': 'vi',
          'history': [for (final entry in history) entry.toJson()],
          'selected_id': ?selectedId,
        },
      );
    } on DioException catch (e) {
      throw AssistantException(_kindOf(e));
    }

    final data = response.data;
    if (data is! Map<String, dynamic>) {
      throw const AssistantException(AssistantErrorKind.server);
    }
    try {
      return Turn.fromJson(data);
    } on FormatException {
      throw const AssistantException(AssistantErrorKind.server);
    } on TypeError {
      throw const AssistantException(AssistantErrorKind.server);
    }
  }

  static AssistantErrorKind _kindOf(DioException e) {
    debugPrint(
      '[assistant] ${e.requestOptions.path} failed: '
      '${e.response?.statusCode ?? e.type.name}',
    );
    switch (e.response?.statusCode) {
      case 401:
        return AssistantErrorKind.unauthorized;
      case 403:
        final data = e.response?.data;
        if (data is Map &&
            data['detail'] is Map &&
            (data['detail'] as Map)['code'] == 'plan_feature_locked') {
          return AssistantErrorKind.planLocked;
        }
        return AssistantErrorKind.server;
      case 409:
        return AssistantErrorKind.noPlan;
      case 429:
        return AssistantErrorKind.quotaExceeded;
      case 502:
      case 503:
        return AssistantErrorKind.aiUnavailable;
      case 504:
        return AssistantErrorKind.timeout;
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => AssistantErrorKind.timeout,
      DioExceptionType.badResponse => AssistantErrorKind.server,
      _ => AssistantErrorKind.network,
    };
  }
}
