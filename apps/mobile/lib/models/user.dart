class AppUser {
  AppUser({
    required this.id,
    required this.email,
    this.displayName,
    required this.timezone,
  });

  final String id;
  final String email;
  final String? displayName;
  final String timezone;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      email: json['email'] as String,
      displayName: json['displayName'] as String?,
      timezone: json['timezone'] as String? ?? 'UTC',
    );
  }

  AppUser copyWith({String? timezone, String? displayName}) {
    return AppUser(
      id: id,
      email: email,
      displayName: displayName ?? this.displayName,
      timezone: timezone ?? this.timezone,
    );
  }
}
