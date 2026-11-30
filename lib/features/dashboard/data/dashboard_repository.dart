import 'package:dio/dio.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../models/dashboard_models.dart';

class DashboardRepository {
  final ApiClient _apiClient;

  DashboardRepository({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  Future<UserProfileModel> getUserProfile() async {
    try {
      final response = await _apiClient.dio.get(ApiEndpoints.me);
      if (response.statusCode == 200 && response.data != null) {
        return UserProfileModel.fromJson(response.data as Map<String, dynamic>);
      }
      throw Exception('User profile not found');
    } on DioException catch (e) {
      throw Exception('Failed to load profile: ${e.message}');
    }
  }

  Future<List<CalendarSlotModel>> getWeekSlots(DateTime day) async {
    try {
      final startOfDay = DateTime(day.year, day.month, day.day);
      final end = DateTime(day.year, day.month, day.day + 7);

      final response = await _apiClient.dio.get(
        ApiEndpoints.calendar,
        queryParameters: {
          'from': startOfDay.toUtc().toIso8601String(),
          'to': end.toUtc().toIso8601String(),
          'includeCancelled': false,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        final items = data['items'] as List<dynamic>? ?? [];
        return items
            .map((e) => CalendarSlotModel.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return [];
    } on DioException catch (e) {
      throw Exception(ApiClient.extractErrorMessage(e));
    }
  }

  List<CalendarSlotModel> upcomingTasks(
    List<CalendarSlotModel> slots,
    DateTime now,
  ) {
    const excluded = {
      'completed',
      'done',
      'skipped',
      'cancelled',
      'canceled',
      'archived',
      'postponed',
      'proposed',
      'missed',
    };
    final future =
        slots
            .where(
              (s) =>
                  s.source.toLowerCase() == 'slot' &&
                  !s.isAllDay &&
                  s.start.isAfter(now) &&
                  s.end.isAfter(s.start) &&
                  (s.taskId?.isNotEmpty == true ||
                      s.groupTaskId?.isNotEmpty == true) &&
                  !excluded.contains(s.status?.toLowerCase()) &&
                  !excluded.contains(s.taskStatus?.toLowerCase()),
            )
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    final seen = <(String?, String?)>{};
    return future
        .where((s) => seen.add((s.taskId, s.groupTaskId)))
        .take(5)
        .toList();
  }

  List<FocusSlotItem> mapToFocusSlots(
    List<CalendarSlotModel> items,
    DateTime now,
  ) {
    final nowMs = now.millisecondsSinceEpoch;

    final rawSlots = items.map((item) {
      final startMs = item.start.millisecondsSinceEpoch;
      final endMs = item.end.millisecondsSinceEpoch;
      final durationMin = item.end.difference(item.start).inMinutes;

      final title =
          (item.subTaskTitle != null && item.subTaskTitle!.trim().isNotEmpty)
          ? item.subTaskTitle!.trim()
          : (item.title.trim().isNotEmpty
                ? item.title.trim()
                : 'Untitled block');

      final descParts = [
        item.projectName?.trim(),
        item.clientName?.trim(),
        item.domainName?.trim(),
      ].whereType<String>().where((s) => s.isNotEmpty).toList();

      final desc = item.explanation?.trim().isNotEmpty == true
          ? item.explanation!.trim()
          : (descParts.isNotEmpty
                ? descParts.join(' · ')
                : 'Focus block from your optimized schedule.');

      final src = item.source.toLowerCase();
      String type;
      if (src == 'google') {
        type = 'meeting';
      } else if (src == 'slot') {
        type = 'focus';
      } else if (src == 'milestone') {
        type = 'reading';
      } else {
        type = 'task';
      }

      String status;
      final stLower = (item.status ?? '').toLowerCase();
      status = switch (stLower) {
        'done' || 'completed' => 'done',
        'skipped' || 'cancelled' || 'canceled' => 'closed',
        'inprogress' || 'overrun' => 'running',
        'missed' => 'late',
        'proposed' || 'postponed' => 'deferred',
        _ => endMs <= nowMs ? 'late' : 'upcoming',
      };

      final tags = <FocusSlotTag>[];
      if (item.groupName != null)
        tags.add(FocusSlotTag(label: item.groupName!));
      if (src == 'google') {
        tags.add(const FocusSlotTag(label: 'Google Calendar', tone: 'muted'));
      }
      if (item.googleEventId != null && item.googleEventId!.isNotEmpty) {
        tags.add(const FocusSlotTag(label: 'Synced', tone: 'success'));
      }
      if (status == 'running') {
        tags.add(const FocusSlotTag(label: 'Focus Peak', tone: 'primary'));
      }
      if (item.subTaskId != null && item.subTaskId!.isNotEmpty) {
        tags.add(const FocusSlotTag(label: 'Atomic Task', tone: 'muted'));
      }
      if (item.taskType != null && item.taskType!.trim().isNotEmpty) {
        tags.add(FocusSlotTag(label: item.taskType!.trim(), tone: 'muted'));
      }
      if (durationMin > 0) {
        final durLabel = durationMin >= 60
            ? '${durationMin ~/ 60}h${durationMin % 60 > 0 ? ' ${durationMin % 60}m' : ''}'
            : '$durationMin min';
        tags.add(FocusSlotTag(label: durLabel, tone: 'muted'));
      }
      if (item.isManualOverride) {
        tags.add(const FocusSlotTag(label: 'Manual', tone: 'warning'));
      }
      if (item.syncFailed) {
        tags.add(const FocusSlotTag(label: '⚠ Sync failed', tone: 'warning'));
      }

      final startStr =
          '${item.start.hour.toString().padLeft(2, '0')}:${item.start.minute.toString().padLeft(2, '0')}';
      final endStr = item.isAllDay
          ? 'All day'
          : '${item.end.hour.toString().padLeft(2, '0')}:${item.end.minute.toString().padLeft(2, '0')}';

      return FocusSlotItem(
        canStart:
            src == "slot" &&
            !item.isAllDay &&
            ![
              "completed",
              "done",
              "skipped",
              "cancelled",
              "canceled",
              "archived",
            ].contains(item.taskStatus?.toLowerCase()) &&
            !["done", "skipped", "cancelled", "proposed"].contains(stLower),
        id: item.id,
        groupTaskId: item.groupTaskId,
        groupSubTaskId: item.groupSubTaskId,
        groupName: item.groupName,
        taskId: item.taskId,
        subTaskId: item.subTaskId,
        start: startStr,
        end: endStr,
        title: title,
        desc: desc,
        type: type,
        status: status,
        tags: tags,
        startMs: startMs,
        endMs: endMs,
        nowMs: nowMs,
      );
    }).toList();

    rawSlots.sort((a, b) => a.startMs.compareTo(b.startMs));
    return withUpNext(rawSlots, nowMs);
  }

  List<FocusSlotItem> withUpNext(List<FocusSlotItem> slots, int nowMs) {
    int nextIdx = -1;
    for (int i = 0; i < slots.length; i++) {
      final s = slots[i];
      if (!s.canStart || s.status == 'done') continue;
      if (s.endMs <= nowMs || !['next', 'upcoming'].contains(s.status))
        continue;
      if (nextIdx == -1 || s.startMs < slots[nextIdx].startMs) {
        nextIdx = i;
      }
    }

    return slots.asMap().entries.map((entry) {
      final i = entry.key;
      final s = entry.value;
      String status;
      if ([
        'done',
        'running',
        'late',
        'closed',
        'deferred',
      ].contains(s.status)) {
        status = s.status;
      } else if (s.endMs <= nowMs) {
        status = 'late';
      } else {
        status = i == nextIdx ? 'next' : 'upcoming';
      }
      return s.copyWith(status: status, nowMs: nowMs);
    }).toList();
  }

  Future<int> getActiveProjectsCount() async {
    try {
      final response = await _apiClient.dio.get(ApiEndpoints.projects);
      if (response.statusCode == 200 && response.data != null) {
        final list = response.data as List<dynamic>;
        return list.length;
      }
      return 0;
    } catch (_) {
      return 0;
    }
  }
}
