class ProfileModel {
  final String id;
  final String email;
  final String fullName;
  final String role;
  final String timeZone;
  final String workDayStart;
  final String workDayEnd;
  final bool worksOnWeekend;
  final int defaultBufferMinutes;
  final int reminderLeadMinutes;
  final bool onboardingCompleted;
  final String planName;
  final DateTime? planEndAt;
  final String googleCalendarStatus;

  ProfileModel({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.timeZone,
    required this.workDayStart,
    required this.workDayEnd,
    required this.worksOnWeekend,
    required this.defaultBufferMinutes,
    required this.reminderLeadMinutes,
    required this.onboardingCompleted,
    required this.planName,
    this.planEndAt,
    required this.googleCalendarStatus,
  });

  factory ProfileModel.fromJson(Map<String, dynamic> json) {
    final sub = json['currentSubscription'] as Map<String, dynamic>?;
    return ProfileModel(
      id: json['id']?.toString() ?? '',
      email: json['email'] ?? '',
      fullName: json['fullName'] ?? 'User',
      role: json['role'] ?? 'User',
      timeZone: json['timeZone'] ?? 'Asia/Ho_Chi_Minh',
      workDayStart: json['workDayStart']?.toString() ?? '08:00:00',
      workDayEnd: json['workDayEnd']?.toString() ?? '18:00:00',
      worksOnWeekend: json['worksOnWeekend'] ?? false,
      defaultBufferMinutes: json['defaultBufferMinutes'] ?? 15,
      reminderLeadMinutes: json['reminderLeadMinutes'] ?? 10,
      onboardingCompleted: json['onboardingCompleted'] ?? false,
      planName: sub?['planName'] as String? ?? 'No active plan',
      planEndAt: sub?['endAt'] != null ? DateTime.tryParse(sub!['endAt']) : null,
      googleCalendarStatus: json['googleCalendarStatus'] ?? 'NotConnected',
    );
  }
}
