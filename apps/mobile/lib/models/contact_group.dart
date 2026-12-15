import 'contact.dart';

/// Member summary embedded in a [ContactGroup] response.
class ContactGroupMember {
  ContactGroupMember({
    required this.contactId,
    required this.name,
    this.photoData,
    required this.warmth,
    this.homeBucket,
  });

  final String contactId;
  final String name;
  final String? photoData;
  final String warmth;
  final String? homeBucket;

  factory ContactGroupMember.fromJson(Map<String, dynamic> json) {
    return ContactGroupMember(
      contactId: json['contactId'] as String,
      name: json['name'] as String,
      photoData: json['photoData'] as String?,
      warmth: json['warmth'] as String? ?? 'no_cadence',
      homeBucket: json['homeBucket'] as String?,
    );
  }
}

/// Named circle of people with its own message cadence.
class ContactGroup {
  ContactGroup({
    required this.id,
    required this.name,
    this.notes,
    this.cadenceDays,
    this.lastMessagedAt,
    this.nextDueAt,
    this.mutedUntil,
    required this.warmth,
    this.homeBucket,
    required this.memberCount,
    this.members = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? notes;
  final int? cadenceDays;
  final DateTime? lastMessagedAt;
  final DateTime? nextDueAt;
  final DateTime? mutedUntil;
  final String warmth;
  final String? homeBucket;
  final int memberCount;
  final List<ContactGroupMember> members;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isDue =>
      homeBucket == 'due' ||
      homeBucket == 'overdue' ||
      warmth == 'due' ||
      warmth == 'overdue' ||
      warmth == 'never';

  factory ContactGroup.fromJson(Map<String, dynamic> json) {
    DateTime? parse(dynamic v) =>
        v == null ? null : DateTime.tryParse(v as String);

    return ContactGroup(
      id: json['id'] as String,
      name: json['name'] as String,
      notes: json['notes'] as String?,
      cadenceDays: json['cadenceDays'] as int?,
      lastMessagedAt: parse(json['lastMessagedAt']),
      nextDueAt: parse(json['nextDueAt']),
      mutedUntil: parse(json['mutedUntil']),
      warmth: json['warmth'] as String? ?? 'no_cadence',
      homeBucket: json['homeBucket'] as String?,
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
      members: ((json['members'] as List?) ?? [])
          .map((e) => ContactGroupMember.fromJson(e as Map<String, dynamic>))
          .toList(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}
