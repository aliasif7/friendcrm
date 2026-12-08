/// Contact DTO from `/v1/contacts` and `/v1/home`.
///
/// [warmth] is PRD relationship state; [homeBucket] is the Home section
/// (`overdue` / `due` / `upcoming` / `ok`) and may be null when not listed.
class Contact {
  Contact({
    required this.id,
    required this.name,
    this.howYouKnowThem,
    this.notes,
    this.email,
    this.phone,
    this.preferredChannel,
    this.cadenceDays,
    this.lastContactedAt,
    this.nextDueAt,
    this.archivedAt,
    this.mutedUntil,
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
  final String? preferredChannel;
  final int? cadenceDays;
  final DateTime? lastContactedAt;
  final DateTime? nextDueAt;
  final DateTime? archivedAt;
  final DateTime? mutedUntil;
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
      preferredChannel: json['preferredChannel'] as String?,
      cadenceDays: json['cadenceDays'] as int?,
      lastContactedAt: parse(json['lastContactedAt']),
      nextDueAt: parse(json['nextDueAt']),
      archivedAt: parse(json['archivedAt']),
      mutedUntil: parse(json['mutedUntil']),
      warmth: json['warmth'] as String? ?? 'no_cadence',
      homeBucket: json['homeBucket'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}

class ReachOutEvent {
  ReachOutEvent({
    required this.id,
    required this.contactId,
    required this.contactedAt,
    this.note,
  });

  final String id;
  final String contactId;
  final DateTime contactedAt;
  final String? note;

  factory ReachOutEvent.fromJson(Map<String, dynamic> json) {
    return ReachOutEvent(
      id: json['id'] as String,
      contactId: json['contactId'] as String,
      contactedAt: DateTime.parse(json['contactedAt'] as String),
      note: json['note'] as String?,
    );
  }
}

class HomeBuckets {
  HomeBuckets({
    required this.overdue,
    required this.due,
    required this.upcoming,
    this.activeCount = 0,
    this.okCount = 0,
  });

  final List<Contact> overdue;
  final List<Contact> due;
  final List<Contact> upcoming;

  /// Non-archived contacts (any cadence). Drives first-contact empty state.
  final int activeCount;

  /// Cadenced contacts that are warm / not due within 7 days (not listed on Home).
  final int okCount;

  bool get bucketsEmpty =>
      overdue.isEmpty && due.isEmpty && upcoming.isEmpty;

  bool get hasAnyContacts => activeCount > 0;

  factory HomeBuckets.fromJson(Map<String, dynamic> json) {
    List<Contact> list(String key) =>
        ((json[key] as List?) ?? [])
            .map((e) => Contact.fromJson(e as Map<String, dynamic>))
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
      activeCount: asInt(json['activeCount']),
      okCount: asInt(json['okCount']),
    );
  }
}
