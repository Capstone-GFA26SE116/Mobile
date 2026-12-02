import 'package:dio/dio.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/token_refresher.dart';
import '../../../core/services/storage_service.dart';
import '../../groups/data/group_repository.dart';
import '../../dashboard/models/dashboard_models.dart';
import '../../projects/models/project_models.dart';
import '../../projects/data/project_repository.dart';
import '../models/schedule_models.dart';

typedef ScheduleRange = ({
  List<CalendarSlotModel> slots,
  bool deadlinesIncomplete,
  Map<String, TaskModel> tasks,
  Map<String, ProjectModel> projects,
  Map<String, String> milestones,
});

class CalendarConnectionRequired implements Exception {
  const CalendarConnectionRequired({required this.reconnect});
  final bool reconnect;
}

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

  Future<Map<String, dynamic>?> workTime(CalendarSlotModel slot) async {
    final path = slot.groupTaskId != null
        ? '/api/group-tasks/${slot.groupTaskId}/time'
        : ApiEndpoints.focusTimeSummary(slot.id);
    return (await _apiClient.dio.get<Map<String, dynamic>>(path)).data;
  }

  Future<ScheduleRange> getCalendarRange(DateTime from, DateTime to) async {
    final taskMap = <String, TaskModel>{};
    final projectMap = <String, ProjectModel>{};
    final response = await _apiClient.dio.get<Map<String, dynamic>>(
      ApiEndpoints.calendar,
      queryParameters: {
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
        'includeCancelled': false,
      },
    );
    final items = response.data?['items'] as List;
    final slots = items
        .cast<Map<String, dynamic>>()
        .where(
          (item) =>
              item['source']?.toString().toLowerCase() == 'slot' &&
              [
                item['taskId'],
                item['groupTaskId'],
              ].any((id) => id is String && id.isNotEmpty) &&
              !const {
                'proposed',
                'postponed',
                'cancelled',
                'canceled',
              }.contains(item['status']?.toString().toLowerCase()),
        )
        .map((data) {
          if (DateTime.tryParse(data['start'] as String? ?? '') == null ||
              DateTime.tryParse(data['end'] as String? ?? '') == null) {
            throw const FormatException(
              'Calendar item has no valid time range.',
            );
          }
          return CalendarSlotModel.fromJson(data);
        })
        .toList();
    final scheduledTaskIds = slots
        .map((slot) => slot.taskId)
        .whereType<String>()
        .toSet();
    final projectRepo = ProjectRepository(apiClient: _apiClient);
    var deadlinesIncomplete = false;
    bool inRange(DateTime? due) =>
        due != null && !due.isBefore(from) && due.isBefore(to);
    try {
      for (final project in await projectRepo.getProjects()) {
        projectMap[project.id] = project;
      }
    } on Exception {
      deadlinesIncomplete = true;
    }
    final projectIds = slots
        .map((s) => s.projectId)
        .whereType<String>()
        .followedBy(projectMap.keys)
        .toSet()
        .toList();
    for (var offset = 0; offset < projectIds.length; offset += 4) {
      await Future.wait(
        projectIds.skip(offset).take(4).map((id) async {
          try {
            projectMap[id] ??= await projectRepo.getProject(id);
          } on Exception {
            /* Details can retry on tap. */
          }
          try {
            for (final task in await projectRepo.getProjectTasks(id)) {
              taskMap[task.id] = task;
              final fixedStart = task.fixedStart?.toLocal();
              final fixedEnd = task.fixedEnd?.toLocal();
              if (task.taskType.toLowerCase() == 'fixed' &&
                  !scheduledTaskIds.contains(task.id) &&
                  !const {
                    'skipped',
                    'cancelled',
                    'canceled',
                  }.contains(task.status.toLowerCase()) &&
                  fixedStart != null &&
                  fixedEnd != null &&
                  fixedStart.isBefore(to) &&
                  fixedEnd.isAfter(from) &&
                  fixedEnd.isAfter(fixedStart)) {
                slots.add(
                  CalendarSlotModel(
                    id: 'task_${task.id}',
                    source: 'FixedTask',
                    title: task.title,
                    start: fixedStart,
                    end: fixedEnd,
                    isAllDay: false,
                    taskId: task.id,
                    taskStatus: task.status,
                    status: task.status,
                    taskType: task.taskType,
                    projectId: id,
                    projectName: projectMap[id]?.name,
                  ),
                );
              }
              final due = task.deadline;
              if (inRange(due)) {
                slots.add(
                  CalendarSlotModel(
                    id: 'deadline_${task.id}',
                    source: 'Deadline',
                    title: task.title,
                    start: due!,
                    end: due,
                    taskDeadline: due,
                    isAllDay: false,
                    taskId: task.id,
                    taskStatus: task.status,
                    status: task.status,
                    taskType: task.taskType,
                    projectId: id,
                    projectName: projectMap[id]?.name,
                  ),
                );
              }
            }
          } on Exception {
            deadlinesIncomplete = true;
          }
        }),
      );
    }
    try {
      for (final task in await GroupRepository(
        _apiClient.dio,
        _aiDio,
      ).myWork()) {
        final due = task.deadline?.toLocal();
        if (inRange(due)) {
          slots.add(
            CalendarSlotModel(
              id: 'group_deadline_${task.taskId}',
              source: 'Deadline',
              title: task.title,
              start: due!,
              end: due,
              taskDeadline: due,
              isAllDay: false,
              groupTaskId: task.taskId,
              groupName: task.groupName,
              status: task.status,
              taskStatus: task.status,
            ),
          );
        }
      }
    } on Exception {
      deadlinesIncomplete = true;
    }
    // Put all-day calendar events first on their day.
    slots.sort((a, b) {
      final compDay = DateTime(
        a.start.year,
        a.start.month,
        a.start.day,
      ).compareTo(DateTime(b.start.year, b.start.month, b.start.day));
      if (compDay != 0) return compDay;
      if (a.isAllDay && !b.isAllDay) return -1;
      if (!a.isAllDay && b.isAllDay) return 1;
      return a.start.compareTo(b.start);
    });

    final milestones = <String, String>{};
    final milestoneProjects = {
      for (final slot in slots)
        if (taskMap[slot.taskId]?.milestoneId != null)
          taskMap[slot.taskId]!.projectId,
    };
    await Future.wait(
      milestoneProjects.map((id) async {
        try {
          for (final m in await projectRepo.getMilestones(id)) {
            milestones[m.id] = m.name;
          }
        } catch (_) {
          // The detail sheet can retry this project's milestones when opened.
        }
      }),
    );
    return (
      slots: slots,
      deadlinesIncomplete: deadlinesIncomplete,
      projects: projectMap,
      tasks: taskMap,
      milestones: milestones,
    );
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
      final data = response.data;
      if (response.statusCode != 200 ||
          data is! Map ||
          data['added'] is! int ||
          data['updated'] is! int ||
          data['cancelled'] is! int) {
        throw const FormatException(
          'Unexpected Google Calendar sync response.',
        );
      }
      if (data['added'] == 0 &&
          data['updated'] == 0 &&
          data['cancelled'] == 0) {
        return 'Google Calendar is up to date.';
      }
      return 'Google Calendar: ${data['added']} added, ${data['updated']} updated, ${data['cancelled']} cancelled.';
    } on DioException catch (e) {
      final msg = ApiClient.extractErrorMessage(
        e,
        'Google Calendar sync failed',
      );
      final body = e.response?.data;
      final code = body is Map ? body['code'] : null;
      if (e.response?.statusCode == 409 &&
          (code == 'GOOGLE_RECONNECT_REQUIRED' ||
              code == 'GOOGLE_CALENDAR_NOT_CONNECTED')) {
        throw CalendarConnectionRequired(
          reconnect: code == 'GOOGLE_RECONNECT_REQUIRED',
        );
      }
      if (e.response?.statusCode == 400 &&
          msg.contains('Chưa kết nối Google Calendar')) {
        throw const CalendarConnectionRequired(reconnect: false);
      }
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
