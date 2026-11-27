import 'package:dio/dio.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/token_refresher.dart';
import '../../../core/services/storage_service.dart';
import '../../dashboard/models/dashboard_models.dart';
import '../../projects/models/project_models.dart';
import '../models/schedule_models.dart';

class ScheduleRepository {
  final ApiClient _apiClient;
  final StorageService _storageService;
  late final Dio _aiDio;

  static String get aiBaseUrl => AppConfig.aiServiceUrl;

  final Map<String, String> _taskTitleCache = {};

  ScheduleRepository({ApiClient? apiClient, StorageService? storageService})
    : _apiClient = apiClient ?? ApiClient(),
      _storageService = storageService ?? StorageService() {
    _aiDio = Dio(
      BaseOptions(
        baseUrl: aiBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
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

  Future<List<CalendarSlotModel>> getCalendarRange(
    DateTime from,
    DateTime to,
  ) async {
    final List<CalendarSlotModel> combinedSlots = [];
    final Set<String> existingSlotTaskIds = {};

    // 1. Fetch scheduled slots and Google events from GET /api/calendar
    try {
      final response = await _apiClient.dio.get(
        ApiEndpoints.calendar,
        queryParameters: {
          'from': from.toUtc().toIso8601String(),
          'to': to.toUtc().toIso8601String(),
          'includeCancelled': false,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        final items = data['items'] as List<dynamic>? ?? [];
        for (final item in items) {
          final slot = CalendarSlotModel.fromJson(item as Map<String, dynamic>);
          combinedSlots.add(slot);
          if (slot.taskId != null && slot.taskId!.isNotEmpty) {
            existingSlotTaskIds.add(slot.taskId!);
          }
        }
      }
    } catch (_) {
      // Continue to project fallback
    }

    // 2. Enrich with Project Tasks (Deadlines and Fixed tasks within the window)
    try {
      final projectRes = await _apiClient.dio.get(ApiEndpoints.projects);
      if (projectRes.statusCode == 200 && projectRes.data != null) {
        final projects = (projectRes.data as List<dynamic>)
            .map((e) => ProjectModel.fromJson(e as Map<String, dynamic>))
            .toList();

        for (final p in projects) {
          try {
            final taskRes = await _apiClient.dio.get(
              ApiEndpoints.projectTasks(p.id),
            );
            if (taskRes.statusCode == 200 && taskRes.data != null) {
              final tasks = (taskRes.data as List<dynamic>)
                  .map((e) => TaskModel.fromJson(e as Map<String, dynamic>))
                  .toList();

              for (final t in tasks) {
                // Populate task title cache for proposal lookup
                _taskTitleCache[t.id] = t.title;

                // A. Tasks with Fixed Start & End inside current view window
                if (t.fixedStart != null && t.fixedEnd != null) {
                  final s = t.fixedStart!;
                  final e = t.fixedEnd!;
                  if (e.isAfter(from) && s.isBefore(to)) {
                    final exists = combinedSlots.any((slot) => slot.id == t.id || (slot.taskId == t.id && !slot.isAllDay));
                    if (!exists) {
                      combinedSlots.add(
                        CalendarSlotModel(
                          id: 'task_${t.id}',
                          source: 'Task',
                          title: t.title,
                          start: s,
                          end: e,
                          isAllDay: false,
                          status: t.status,
                          taskId: t.id,
                          projectId: p.id,
                          projectName: p.name,
                          taskType: t.taskType,
                        ),
                      );
                    }
                  }
                }

                // B. Tasks with Deadlines inside current view window
                if (t.deadline != null) {
                  final dl = t.deadline!;
                  if (dl.isAfter(from.subtract(const Duration(days: 1))) &&
                      dl.isBefore(to.add(const Duration(days: 1)))) {
                    final deadlineId = 'deadline_${t.id}';
                    final alreadyHasDeadline = combinedSlots.any((slot) => slot.id == deadlineId);
                    if (!alreadyHasDeadline) {
                      combinedSlots.add(
                        CalendarSlotModel(
                          id: deadlineId,
                          source: 'Deadline',
                          title: t.title,
                          start: DateTime(dl.year, dl.month, dl.day, 9, 0),
                          end: DateTime(dl.year, dl.month, dl.day, 10, 0),
                          isAllDay: true,
                          status: t.status,
                          taskId: t.id,
                          projectId: p.id,
                          projectName: p.name,
                          taskType: t.taskType,
                        ),
                      );
                    }
                  }
                }
              }
            }
          } catch (_) {}
        }
      }
    } catch (_) {}

    // Sort all events by start time, with all-day / deadlines first on the same day
    combinedSlots.sort((a, b) {
      final compDay = DateTime(a.start.year, a.start.month, a.start.day)
          .compareTo(DateTime(b.start.year, b.start.month, b.start.day));
      if (compDay != 0) return compDay;
      if (a.isAllDay && !b.isAllDay) return -1;
      if (!a.isAllDay && b.isAllDay) return 1;
      return a.start.compareTo(b.start);
    });

    return combinedSlots;
  }

  Future<AiProposalResponse> proposeSchedule({
    List<String>? taskIds,
    String language = 'en',
  }) async {
    // 1. Primary: Call POST /schedule/propose on AI Service
    try {
      final aiResponse = await _aiDio.post(
        ApiEndpoints.aiSchedulePropose,
        data: {
          if (taskIds != null && taskIds.isNotEmpty) 'task_ids': taskIds,
          'language': language,
        },
      );

      if (aiResponse.statusCode == 200 && aiResponse.data != null) {
        final parsed = AiProposalResponse.fromJson(
          aiResponse.data as Map<String, dynamic>,
        );
        return await _enrichProposalTaskTitles(parsed);
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 429) {
        throw Exception('AI quota exceeded. Please try again later.');
      }
      throw Exception(ApiClient.extractErrorMessage(e));
    }
    throw Exception('Could not load the schedule proposal.');
  }

  Future<AiProposalResponse?> getPendingProposal() async {
    try {
      final response = await _apiClient.dio.get(ApiEndpoints.pendingProposal);
      if (response.statusCode == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        final proposal = AiProposalResponse.fromJson(data);
        return await _enrichProposalTaskTitles(proposal);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<AiProposalResponse> _enrichProposalTaskTitles(
    AiProposalResponse proposal,
  ) async {
    if (proposal.slots.isEmpty) return proposal;

    final needsEnrich = proposal.slots.any(
      (s) => s.taskTitle == null || s.taskTitle!.isEmpty,
    );
    if (!needsEnrich) return proposal;

    if (_taskTitleCache.isEmpty) {
      try {
        final projectRes = await _apiClient.dio.get(ApiEndpoints.projects);
        if (projectRes.statusCode == 200 && projectRes.data != null) {
          final projects = (projectRes.data as List<dynamic>).map(
            (e) => ProjectModel.fromJson(e as Map<String, dynamic>),
          );
          for (final p in projects) {
            try {
              final taskRes = await _apiClient.dio.get(
                ApiEndpoints.projectTasks(p.id),
              );
              if (taskRes.statusCode == 200 && taskRes.data != null) {
                final tasks = (taskRes.data as List<dynamic>).map(
                  (e) => TaskModel.fromJson(e as Map<String, dynamic>),
                );
                for (final t in tasks) {
                  _taskTitleCache[t.id] = t.title;
                }
              }
            } catch (_) {}
          }
        }
      } catch (_) {}
    }

    final enrichedSlots = proposal.slots.map((s) {
      if (s.taskTitle != null && s.taskTitle!.isNotEmpty) return s;
      final title =
          _taskTitleCache[s.taskId] ?? 'Focus Session (${s.proposedMinutes}m)';
      return s.copyWith(taskTitle: title);
    }).toList();

    return proposal.copyWith(slots: enrichedSlots);
  }

  Future<void> approveProposal(String proposalId) async {
    try {
      final response = await _apiClient.dio.post(
        ApiEndpoints.approveProposal(proposalId),
      );
      if (response.statusCode != 200) {
        throw Exception('Failed to approve proposal');
      }
    } on DioException catch (e) {
      final msg = ApiClient.extractErrorMessage(
        e,
        'Failed to approve proposal',
      );
      throw Exception('Failed to approve proposal: $msg');
    }
  }

  Future<void> cancelSlot(String slotId) async {
    try {
      await _apiClient.dio.delete(ApiEndpoints.scheduleSlotDetail(slotId));
    } on DioException catch (e) {
      final msg = ApiClient.extractErrorMessage(e, 'Failed to cancel slot');
      throw Exception('Failed to cancel slot: $msg');
    }
  }

  Future<String> syncGoogleCalendar() async {
    try {
      final response = await _apiClient.dio.post(
        ApiEndpoints.googleCalendarSync,
      );
      if (response.statusCode == 200 && response.data != null) {
        final syncedCount = response.data['syncedEventsCount'] ?? 0;
        return 'Successfully synced $syncedCount events from Google Calendar';
      }
      return 'Google Calendar synced successfully';
    } on DioException catch (e) {
      final msg = ApiClient.extractErrorMessage(
        e,
        'Google Calendar sync failed',
      );
      throw Exception('Google Calendar sync failed: $msg');
    }
  }

  Future<String> getGoogleCalendarStatus() async {
    try {
      final response = await _apiClient.dio.get(
        ApiEndpoints.googleCalendarStatus,
      );
      if (response.statusCode == 200 && response.data != null) {
        return response.data['status'] as String? ?? 'NotConnected';
      }
      return 'NotConnected';
    } catch (_) {
      return 'NotConnected';
    }
  }
}
