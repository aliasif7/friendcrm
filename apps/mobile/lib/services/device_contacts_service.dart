import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart' as fc;

import '../models/device_contact_candidate.dart';

enum DeviceContactsPermission {
  granted,
  denied,
  unsupported,
}

/// Reads the device phone book. Permission is requested only when the user
/// starts import — never on app launch.
class DeviceContactsService {
  const DeviceContactsService();

  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  Future<DeviceContactsPermission> requestPermission() async {
    if (!isSupported) return DeviceContactsPermission.unsupported;
    final granted = await fc.FlutterContacts.requestPermission(readonly: true);
    return granted
        ? DeviceContactsPermission.granted
        : DeviceContactsPermission.denied;
  }

  Future<List<DeviceContactCandidate>> loadCandidates() async {
    if (!isSupported) return const [];

    final contacts = await fc.FlutterContacts.getContacts(
      withProperties: true,
      sorted: true,
      deduplicateProperties: true,
    );

    final out = <DeviceContactCandidate>[];
    for (final contact in contacts) {
      final name = contact.displayName.trim();
      if (name.isEmpty) continue;

      String? phone;
      if (contact.phones.isNotEmpty) {
        final number = contact.phones.first.number.trim();
        if (number.isNotEmpty) phone = number;
      }

      String? email;
      if (contact.emails.isNotEmpty) {
        final address = contact.emails.first.address.trim();
        if (address.isNotEmpty) email = address;
      }

      out.add(
        DeviceContactCandidate(
          id: contact.id,
          name: name,
          phone: phone,
          email: email,
        ),
      );
    }
    return out;
  }
}
