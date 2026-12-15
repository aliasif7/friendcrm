import 'package:flutter/material.dart';

/// Picks snooze duration: 1, 3, or 7 days. Returns null if dismissed.
Future<int?> showSnoozeSheet(BuildContext context) {
  return showModalBottomSheet<int>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          const ListTile(
            title: Text('Remind me later'),
            subtitle: Text('Defers the nudge — does not log that you talked'),
          ),
          ListTile(
            title: const Text('Remind me tomorrow'),
            onTap: () => Navigator.pop(ctx, 1),
          ),
          ListTile(
            title: const Text('In three days'),
            onTap: () => Navigator.pop(ctx, 3),
          ),
          ListTile(
            title: const Text('Next week'),
            onTap: () => Navigator.pop(ctx, 7),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

String snoozeLabel(int days) {
  if (days == 1) return 'tomorrow';
  if (days == 3) return 'in three days';
  return 'next week';
}
