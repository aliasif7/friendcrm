import 'contact_group.dart';

/// Contact DTO from `/v1/contacts` and `/v1/home`.
///
/// [warmth] is PRD relationship state; [homeBucket] is the Home section
/// (`overdue` / `due` / `upcoming` / `ok`) and may be null when not listed
/// (e.g. no cadence — still shown under Warm connections on Home).
class Contact {
  Contact({
    required this.id,
    required this.name,
    this.howYouKnowThem,
    this.notes,
    this.email,
    this.phone,
    this.linkedinUrl,
    this.instagramHandle,
    this.preferredChannel,
    this.cadenceDays,
    this.lastContactedAt,
    this.nextDueAt,
    this.archivedAt,
    this.mutedUntil,
    this.photoData,
    required this.warmth,
    this.homeBucket,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? howYouKnowThem;
  final String? notes;
  final String? email;
  final String? phone;
  final String? linkedinUrl;
  final String? instagramHandle;
  final String? preferredChannel;
  final int? cadenceDays;
  final DateTime? lastContactedAt;
  final DateTime? nextDueAt;
  final DateTime? archivedAt;
  final DateTime? mutedUntil;
  /// Base64-encoded JPEG/PNG for the avatar (no data-URI prefix).
  final String? photoData;
  /// API warmth — never use `upcoming` here (that is [homeBucket] only).
  final String warmth;
  final String? homeBucket;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isArchived => archivedAt != null;

  factory Contact.fromJson(Map<String, dynamic> json) {
    DateTime? parse(dynamic v) =>
        v == null ? null : DateTime.tryParse(v as String);

    return Contact(
      id: json['id'] as String,
      name: json['name'] as String,
      howYouKnowThem: json['howYouKnowThem'] as String?,
      notes: json['notes'] as String?,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      linkedinUrl: json['linkedinUrl'] as String?,
      instagramHandle: json['instagramHandle'] as String?,
      preferredChannel: json['preferredChannel'] as String?,
      cadenceDays: json['cadenceDays'] as int?,
      lastContactedAt: parse(json['lastContactedAt']),
      nextDueAt: parse(json['nextDueAt']),
      archivedAt: parse(json['archivedAt']),
      mutedUntil: parse(json['mutedUntil']),
      photoData: json['photoData'] as String?,
      warmth: json['warmth'] as String? ?? 'no_cadence',
      homeBucket: json['homeBucket'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}

/// Timeline event: hello ([isReachOut]), defer ([isSnooze]), or life news ([isLifeUpdate]).
class ReachOutEvent {
  ReachOutEvent({
    required this.id,
    required this.contactId,
    required this.kind,
    required this.contactedAt,
    this.note,
    this.snoozeDays,
    this.updateType,
    this.sourceUrl,
    this.imageData,
  });

  final String id;
  final String contactId;
  /// `reach_out` | `snooze` | `life_update`
  final String kind;
  final DateTime contactedAt;
  final String? note;
  final int? snoozeDays;
  /// For life_update: new_job | promotion | anniversary | birthday | travel | other.
  final String? updateType;
  final String? sourceUrl;
  /// Base64 JPEG/PNG for an update screenshot/photo (no data-URI prefix).
  final String? imageData;

  bool get isReachOut => kind == 'reach_out';
  bool get isSnooze => kind == 'snooze';
  bool get isLifeUpdate => kind == 'life_update';
  bool get hasImage => imageData?.trim().isNotEmpty == true;

  factory ReachOutEvent.fromJson(Map<String, dynamic> json) {
    return ReachOutEvent(
      id: json['id'] as String,
      contactId: json['contactId'] as String,
      kind: json['kind'] as String? ?? 'reach_out',
      contactedAt: DateTime.parse(json['contactedAt'] as String),
      note: json['note'] as String?,
      snoozeDays: json['snoozeDays'] as int?,
      updateType: json['updateType'] as String?,
      sourceUrl: json['sourceUrl'] as String?,
      imageData: json['imageData'] as String?,
    );
  }
}

class HomeBuckets {
  HomeBuckets({
    required this.overdue,
    required this.due,
    required this.upcoming,
    this.warm = const [],
    this.dueGroups = const [],
    this.upcomingGroups = const [],
    this.activeCount = 0,
    this.okCount = 0,
  });

  final List<Contact> overdue;
  final List<Contact> due;
  final List<Contact> upcoming;

  /// Warm / on-cadence / no-cadence people — everyone not due or upcoming.
  final List<Contact> warm;

  /// Groups that need a message now (due / overdue).
  final List<ContactGroup> dueGroups;

  /// Groups due within the next 7 days.
  final List<ContactGroup> upcomingGroups;

  /// Non-archived contacts (any cadence). Drives first-contact empty state.
  final int activeCount;

  /// Cadenced contacts that are warm / not due within 7 days.
  final int okCount;

  /// People who need a message now, overdue first then due, by nextDueAt.
  List<Contact> get reachOut {
    final list = [...overdue, ...due];
    list.sort((a, b) {
      final aOverdue = a.homeBucket == 'overdue' || a.warmth == 'overdue' || a.warmth == 'never';
      final bOverdue = b.homeBucket == 'overdue' || b.warmth == 'overdue' || b.warmth == 'never';
      if (aOverdue != bOverdue) return aOverdue ? -1 : 1;
      final aDue = a.nextDueAt;
      final bDue = b.nextDueAt;
      if (aDue == null && bDue == null) {
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }
      if (aDue == null) return 1;
      if (bDue == null) return -1;
      final byDue = aDue.compareTo(bDue);
      if (byDue != 0) return byDue;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  bool get bucketsEmpty =>
      overdue.isEmpty &&
      due.isEmpty &&
      upcoming.isEmpty &&
      warm.isEmpty &&
      dueGroups.isEmpty &&
      upcomingGroups.isEmpty;

  bool get hasAnyContacts => activeCount > 0;

  factory HomeBuckets.fromJson(Map<String, dynamic> json) {
    List<Contact> list(String key) =>
        ((json[key] as List?) ?? [])
            .map((e) => Contact.fromJson(e as Map<String, dynamic>))
            .toList();
    List<ContactGroup> groupList(String key) =>
        ((json[key] as List?) ?? [])
            .map((e) => ContactGroup.fromJson(e as Map<String, dynamic>))
            .toList();
    int asInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse('$v') ?? 0;
    }

    return HomeBuckets(
      overdue: list('overdue'),
      due: list('due'),
      upcoming: list('upcoming'),
      warm: list('warm'),
      dueGroups: groupList('dueGroups'),
      upcomingGroups: groupList('upcomingGroups'),
      activeCount: asInt(json['activeCount']),
      okCount: asInt(json['okCount']),
    );
  }
}
