import 'package:flutter/material.dart';

import '../theme/warm_copy.dart';

/// Picks a defer length. [cadenceDays] adds “until the next reminder”.
/// Returns null if dismissed. Does not log that you talked.
Future<int?> showSnoozeSheet(BuildContext context, {int? cadenceDays}) {
  final rhythm = cadenceRhythmLabel(cadenceDays);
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
          if (cadenceDays != null)
            ListTile(
              title: const Text('Until the next reminder'),
              subtitle: Text(
                rhythm == null
                    ? 'In $cadenceDays days, based on how often you check in'
                    : '$rhythm · in $cadenceDays days',
              ),
              onTap: () => Navigator.pop(ctx, cadenceDays),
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
  if (days == 7) return 'next week';
  return 'in $days days';
}
