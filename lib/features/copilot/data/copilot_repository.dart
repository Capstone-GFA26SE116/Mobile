import 'package:dio/dio.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/token_refresher.dart';
import '../../../core/services/storage_service.dart';
import '../models/copilot_models.dart';

class CopilotRepository {
  final StorageService _storageService;
  late final Dio _aiDio;

  static String get aiBaseUrl => AppConfig.aiServiceUrl;

  CopilotRepository({StorageService? storageService})
    : _storageService = storageService ?? StorageService() {
    _aiDio = Dio(
      BaseOptions(
        baseUrl: aiBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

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

  Future<List<CopilotMessage>> getTaskChat(String taskId) async {
    try {
      final response = await _aiDio.get('/chat/tasks/$taskId');
      if (response.statusCode == 200 && response.data != null) {
        final messagesRaw = response.data['messages'] as List<dynamic>? ?? [];
        return messagesRaw
            .map((m) => CopilotMessage.fromJson(m as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {
      // Fallback when AI service is offline or unreachable
    }
    return [];
  }

  Future<CopilotMessage> sendTaskMessage(String taskId, String message) async {
    final response = await _aiDio.post(
      '/chat/tasks/$taskId/messages',
      data: {'message': message},
    );
    return CopilotMessage.fromJson(
      response.data['ai_message'] as Map<String, dynamic>,
    );
  }

  Future<void> applyDraft(
    String taskId,
    String messageId,
    List<CopilotSubtaskDraft> subtasks,
  ) async {
    await _aiDio.post(
      '/chat/tasks/$taskId/apply',
      data: {
        'message_id': messageId,
        'subtasks': [
          for (final subtask in subtasks)
            {'title': subtask.title, 'estimated_minutes': subtask.minutes},
        ],
      },
    );
  }

  // ==========================================
  // PROJECT CHAT APIS (FR-08b-1)
  // ==========================================

  /// 1. Start Chat: POST /chat/projects/{project_id}/conversations
  Future<ProjectConversationModel?> startProjectChat(String projectId) async {
    try {
      final response = await _aiDio.post(
        ApiEndpoints.aiProjectConversations(projectId),
      );
      if ((response.statusCode == 200 || response.statusCode == 201) &&
          response.data != null) {
        return ProjectConversationModel.fromJson(
          response.data as Map<String, dynamic>,
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// 2. List Chats: GET /chat/projects/{project_id}/conversations
  Future<List<ProjectConversationModel>> listProjectChats(
    String projectId,
  ) async {
    try {
      final response = await _aiDio.get(
        ApiEndpoints.aiProjectConversations(projectId),
      );
      if (response.statusCode == 200 && response.data != null) {
        final listRaw = response.data as List<dynamic>? ?? [];
        return listRaw
            .map(
              (c) =>
                  ProjectConversationModel.fromJson(c as Map<String, dynamic>),
            )
            .toList();
      }
    } catch (_) {
      // Return empty or fallback
    }
    return [];
  }

  /// 3. Send Message: POST /chat/conversations/{conversation_id}/messages
  Future<ProjectChatTurn?> sendProjectChatMessage(
    String conversationId,
    String message,
  ) async {
    try {
      final response = await _aiDio.post(
        ApiEndpoints.aiConversationMessages(conversationId),
        data: {'message': message},
      );
      if (response.statusCode == 200 && response.data != null) {
        return ProjectChatTurn.fromJson(response.data as Map<String, dynamic>);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// 4. Get Chat: GET /chat/conversations/{conversation_id}
  Future<ProjectChatDetail?> getProjectChat(String conversationId) async {
    try {
      final response = await _aiDio.get(
        ApiEndpoints.aiConversationDetail(conversationId),
      );
      if (response.statusCode == 200 && response.data != null) {
        return ProjectChatDetail.fromJson(
          response.data as Map<String, dynamic>,
        );
      }
    } catch (_) {
      // Fallback
    }
    return null;
  }

  Future<Map<String, dynamic>> applyAndSchedule(
    String conversationId,
    String messageId,
    String language, {
    List<Map<String, dynamic>>? milestones,
  }) async {
    final response = await _aiDio.post(
      '/chat/conversations/$conversationId/apply-and-schedule',
      data: {
        'message_id': messageId,
        'language': language,
        if (milestones != null) 'milestones': milestones,
      },
    );
    return response.data as Map<String, dynamic>;
  }

  /// Apply Draft: POST /chat/conversations/{conversation_id}/apply
  Future<bool> applyProjectDraft(
    String conversationId,
    String messageId, {
    List<Map<String, dynamic>>? milestones,
  }) async {
    try {
      final response = await _aiDio.post(
        ApiEndpoints.aiConversationApply(conversationId),
        data: {
          'message_id': messageId,
          if (milestones != null) 'milestones': milestones,
        },
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return true;
      }
    } catch (_) {
      return false;
    }
    return false;
  }
}
