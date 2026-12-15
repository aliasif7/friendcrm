import 'package:flutter/foundation.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:flutter_native_contact_picker/model/contact.dart' as native;

import '../models/device_contact_candidate.dart';

/// Opens the OS phone-book picker (full address book UI).
///
/// Uses the system contact picker so every visit shows the full phone book —
/// not a leftover list limited by prior "Selected Contacts" authorization.
/// No READ_CONTACTS / full address-book permission is required for picking.
class DeviceContactsService {
  DeviceContactsService({FlutterNativeContactPicker? picker})
      : _picker = picker ?? FlutterNativeContactPicker();

  final FlutterNativeContactPicker _picker;

  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// Opens the native picker and returns one or more people.
  ///
  /// iOS supports multi-select in one sheet. Android opens a single-contact
  /// picker; call again for each additional person.
  Future<List<DeviceContactCandidate>> pickFromPhoneBook() async {
    if (!isSupported) return const [];

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final contacts = await _picker.selectContacts();
      if (contacts == null || contacts.isEmpty) return const [];
      return contacts
          .map(_toCandidate)
          .whereType<DeviceContactCandidate>()
          .toList();
    }

    final contact = await _picker.selectContact();
    final candidate = contact == null ? null : _toCandidate(contact);
    return candidate == null ? const [] : [candidate];
  }

  DeviceContactCandidate? _toCandidate(native.Contact contact) {
    final name = contact.fullName?.trim() ?? '';
    if (name.isEmpty) return null;

    String? phone;
    final selected = contact.selectedPhoneNumber?.trim();
    if (selected != null && selected.isNotEmpty) {
      phone = selected;
    } else if (contact.phoneNumbers != null && contact.phoneNumbers!.isNotEmpty) {
      final first = contact.phoneNumbers!.first.trim();
      if (first.isNotEmpty) phone = first;
    }

    // Stable-enough key for this import session (picker has no durable id).
    final id = '$name|${phone ?? ''}';
    return DeviceContactCandidate(
      id: id,
      name: name,
      phone: phone,
      email: null,
    );
  }
}
