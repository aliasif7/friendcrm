import 'package:flutter/material.dart';

import '../services/contact_import_matcher.dart';

enum SamePersonChoice { samePerson, differentPeople }

/// Ask whether an incoming person and an existing Ember contact are one person.
Future<SamePersonChoice?> showSamePersonConfirmDialog({
  required BuildContext context,
  required String incomingName,
  required DetailMatch match,
}) {
  final existing = match.contact;
  final incomingLabel =
      incomingName.trim().isEmpty ? 'This person' : incomingName.trim();
  final existingLabel =
      existing.name.trim().isEmpty ? 'someone already in Ember' : existing.name.trim();

  return showDialog<SamePersonChoice>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Same person?'),
        content: Text(
          '$incomingLabel and $existingLabel share the same ${match.kindLabel}'
          ' (${match.value}). Are they the same person?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(SamePersonChoice.differentPeople),
            child: const Text('No, different people'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(SamePersonChoice.samePerson),
            child: const Text('Yes, same person'),
          ),
        ],
      );
    },
  );
}
