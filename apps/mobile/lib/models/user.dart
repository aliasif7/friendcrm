class AppUser {
  AppUser({
    required this.id,
    required this.email,
    this.displayName,
    required this.timezone,
    this.dailyReminderEnabled = false,
    this.dailyReminderTime = '09:00',
  });

  final String id;
  final String email;
  final String? displayName;
  final String timezone;

  /// Optional once-a-day push reminder. Off unless the user turns it on.
  final bool dailyReminderEnabled;

  /// Local time of day for the daily reminder, 24-hour `HH:MM`.
  final String dailyReminderTime;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      email: json['email'] as String,
      displayName: json['displayName'] as String?,
      timezone: json['timezone'] as String? ?? 'UTC',
      dailyReminderEnabled: json['dailyReminderEnabled'] as bool? ?? false,
      dailyReminderTime: json['dailyReminderTime'] as String? ?? '09:00',
    );
  }

  AppUser copyWith({
    String? timezone,
    String? displayName,
    bool? dailyReminderEnabled,
    String? dailyReminderTime,
  }) {
    return AppUser(
      id: id,
      email: email,
      displayName: displayName ?? this.displayName,
      timezone: timezone ?? this.timezone,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderTime: dailyReminderTime ?? this.dailyReminderTime,
    );
  }
}
