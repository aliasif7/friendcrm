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

/// Index of people already in Ember, used to avoid duplicate imports.
class ExistingContactIndex {
  ExistingContactIndex();

  final Set<String> phones = {};
  final Set<String> emails = {};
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
    if (phone != null) phones.add(phone);
    if (email != null) emails.add(email);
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
  }) {
    final phoneKey = normalizePhoneKey(phone);
    final emailKey = normalizeEmailKey(email);
    final nameKey = normalizeNameKey(name);
    if (phoneKey != null) phones.add(phoneKey);
    if (emailKey != null) emails.add(emailKey);
    if (nameKey.isNotEmpty) {
      allNames.add(nameKey);
      if (phoneKey == null && emailKey == null) {
        namesWithoutDetails.add(nameKey);
      }
    }
  }

  /// True when this device person is already represented in Ember.
  ///
  /// Matches on phone or email when present. Name alone only matches when
  /// the device entry has no phone/email (or matches a name-only Ember row),
  /// so two different people named Alex with different numbers stay distinct.
  bool alreadyExists(DeviceContactCandidate candidate) {
    final phone = normalizePhoneKey(candidate.phone);
    if (phone != null && phones.contains(phone)) return true;

    final email = normalizeEmailKey(candidate.email);
    if (email != null && emails.contains(email)) return true;

    final name = normalizeNameKey(candidate.name);
    if (name.isEmpty) return false;

    if (phone == null && email == null) {
      return allNames.contains(name);
    }

    // Device has details that didn't match — only treat as duplicate when an
    // existing name-only Ember contact shares the exact name.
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
/// Defaults to a monthly reminder rhythm so imported people land on Home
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
    'cadenceDays': 30,
  };
}
