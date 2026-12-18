import '../models/cadence.dart';
import '../models/contact.dart';
import '../models/device_contact_candidate.dart';

/// Digits-only phone key. Uses the last 10 digits when longer so
/// +1-555-123-4567 and 5551234567 match.
String? normalizePhoneKey(String? phone) {
  if (phone == null) return null;
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  if (digits.length > 10) return digits.substring(digits.length - 10);
  return digits;
}

String? normalizeEmailKey(String? email) {
  if (email == null) return null;
  final trimmed = email.trim().toLowerCase();
  if (trimmed.isEmpty) return null;
  // Soft format check — API rejects invalid emails on create.
  if (!trimmed.contains('@') || trimmed.startsWith('@') || trimmed.endsWith('@')) {
    return null;
  }
  return trimmed;
}

String normalizeNameKey(String name) => name.trim().toLowerCase();

enum DetailMatchKind { phone, email }

/// An existing Ember person who shares a phone or email with an incoming one.
class DetailMatch {
  const DetailMatch({
    required this.contact,
    required this.kind,
    required this.value,
  });

  final Contact contact;
  final DetailMatchKind kind;
  final String value;

  String get kindLabel => kind == DetailMatchKind.phone ? 'phone' : 'email';
}

/// Index of people already in Ember, used to avoid duplicate imports.
class ExistingContactIndex {
  ExistingContactIndex();

  final Map<String, Contact> byPhone = {};
  final Map<String, Contact> byEmail = {};
  final Set<String> namesWithoutDetails = {};
  final Set<String> allNames = {};

  factory ExistingContactIndex.fromContacts(Iterable<Contact> contacts) {
    final index = ExistingContactIndex();
    for (final c in contacts) {
      index.addEmberContact(c);
    }
    return index;
  }

  void addEmberContact(Contact contact) {
    final phone = normalizePhoneKey(contact.phone);
    final email = normalizeEmailKey(contact.email);
    final name = normalizeNameKey(contact.name);
    if (phone != null) byPhone.putIfAbsent(phone, () => contact);
    if (email != null) byEmail.putIfAbsent(email, () => contact);
    if (name.isNotEmpty) {
      allNames.add(name);
      if (phone == null && email == null) {
        namesWithoutDetails.add(name);
      }
    }
  }

  void rememberImported({
    required String name,
    String? phone,
    String? email,
    Contact? asContact,
  }) {
    if (asContact != null) {
      addEmberContact(asContact);
      return;
    }
    final phoneKey = normalizePhoneKey(phone);
    final emailKey = normalizeEmailKey(email);
    final nameKey = normalizeNameKey(name);
    // Placeholder row so the same phone/email is not created twice in one batch.
    final stub = Contact(
      id: 'pending-${phoneKey ?? emailKey ?? nameKey}',
      name: name,
      phone: phone,
      email: email,
      warmth: 'no_cadence',
      createdAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
    if (phoneKey != null) byPhone.putIfAbsent(phoneKey, () => stub);
    if (emailKey != null) byEmail.putIfAbsent(emailKey, () => stub);
    if (nameKey.isNotEmpty) {
      allNames.add(nameKey);
      if (phoneKey == null && emailKey == null) {
        namesWithoutDetails.add(nameKey);
      }
    }
  }

  /// Phone or email collision with someone already in Ember (excluding [excludeId]).
  DetailMatch? findDetailMatch({
    String? phone,
    String? email,
    String? excludeId,
  }) {
    final phoneKey = normalizePhoneKey(phone);
    if (phoneKey != null) {
      final hit = byPhone[phoneKey];
      if (hit != null && hit.id != excludeId) {
        return DetailMatch(
          contact: hit,
          kind: DetailMatchKind.phone,
          value: hit.phone?.trim().isNotEmpty == true
              ? hit.phone!.trim()
              : phoneKey,
        );
      }
    }

    final emailKey = normalizeEmailKey(email);
    if (emailKey != null) {
      final hit = byEmail[emailKey];
      if (hit != null && hit.id != excludeId) {
        return DetailMatch(
          contact: hit,
          kind: DetailMatchKind.email,
          value: hit.email ?? emailKey,
        );
      }
    }

    return null;
  }

  /// True when this device person is already represented in Ember.
  ///
  /// Matches on phone or email when present. Name alone only matches when
  /// the device entry has no phone/email (or matches a name-only Ember row),
  /// so two different people named Alex with different numbers stay distinct.
  bool alreadyExists(DeviceContactCandidate candidate) {
    if (findDetailMatch(phone: candidate.phone, email: candidate.email) != null) {
      return true;
    }

    final phone = normalizePhoneKey(candidate.phone);
    final email = normalizeEmailKey(candidate.email);
    final name = normalizeNameKey(candidate.name);
    if (name.isEmpty) return false;

    if (phone == null && email == null) {
      return allNames.contains(name);
    }

    // Device has details that didn't match — only treat as duplicate when an
    // existing name-only Ember contact shares the exact name.
    return namesWithoutDetails.contains(name);
  }

  /// Name-only collision (no shared phone/email). Safe to auto-skip on import.
  bool isNameOnlyDuplicate(DeviceContactCandidate candidate) {
    if (findDetailMatch(phone: candidate.phone, email: candidate.email) != null) {
      return false;
    }
    final phone = normalizePhoneKey(candidate.phone);
    final email = normalizeEmailKey(candidate.email);
    final name = normalizeNameKey(candidate.name);
    if (name.isEmpty) return false;
    if (phone == null && email == null) {
      return allNames.contains(name);
    }
    return namesWithoutDetails.contains(name);
  }
}

class ImportMatch {
  const ImportMatch({
    required this.candidate,
    required this.alreadyInEmber,
  });

  final DeviceContactCandidate candidate;
  final bool alreadyInEmber;
}

List<ImportMatch> matchDeviceContacts({
  required Iterable<DeviceContactCandidate> device,
  required ExistingContactIndex index,
}) {
  final matches = <ImportMatch>[];
  for (final candidate in device) {
    if (candidate.name.trim().isEmpty) continue;
    matches.add(
      ImportMatch(
        candidate: candidate,
        alreadyInEmber: index.alreadyExists(candidate),
      ),
    );
  }
  matches.sort(
    (a, b) => a.candidate.name.toLowerCase().compareTo(
          b.candidate.name.toLowerCase(),
        ),
  );
  return matches;
}

/// Body for POST /contacts from a device candidate.
///
/// Defaults to a six-month reminder rhythm so imported people land on Home
/// with a clear cadence. Users can change it later.
Map<String, dynamic> emberBodyFromDeviceContact(DeviceContactCandidate c) {
  final email = normalizeEmailKey(c.email);
  final phone = c.phone?.trim();
  String? phoneValue;
  if (phone != null && phone.isNotEmpty) {
    phoneValue = phone.length <= 40 ? phone : phone.substring(0, 40);
  }

  String? channel;
  if (phoneValue != null) {
    channel = 'text';
  } else if (email != null) {
    channel = 'email';
  }

  return {
    'name': c.name.trim(),
    'howYouKnowThem': 'From your phone',
    'email': email,
    'phone': phoneValue,
    'preferredChannel': channel,
    'cadenceDays': kDefaultContactCadenceDays,
  };
}

bool _blank(String? value) => value == null || value.trim().isEmpty;

/// PATCH body that fills empty fields on [existing] from [incoming].
///
/// Does not overwrite name or non-empty details. Empty map means nothing to merge.
Map<String, dynamic> mergeIncomingIntoExisting(
  Contact existing,
  Map<String, dynamic> incoming,
) {
  final patch = <String, dynamic>{};

  void fillString(String key, String? existingValue) {
    if (!_blank(existingValue)) return;
    final next = incoming[key];
    if (next is String && next.trim().isNotEmpty) {
      patch[key] = next.trim();
    } else if (next != null && next is! String) {
      // ignore unexpected shapes
    }
  }

  fillString('howYouKnowThem', existing.howYouKnowThem);
  fillString('notes', existing.notes);
  fillString('email', existing.email);
  fillString('phone', existing.phone);

  if (existing.preferredChannel == null &&
      incoming['preferredChannel'] is String &&
      (incoming['preferredChannel'] as String).isNotEmpty) {
    patch['preferredChannel'] = incoming['preferredChannel'];
  }

  if (_blank(existing.photoData) &&
      incoming['photoData'] is String &&
      (incoming['photoData'] as String).isNotEmpty) {
    patch['photoData'] = incoming['photoData'];
  }

  return patch;
}
