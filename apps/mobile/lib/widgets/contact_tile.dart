import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/contact.dart';

class ContactTile extends StatelessWidget {
  const ContactTile({
    super.key,
    required this.contact,
    required this.onTap,
    this.trailingLabel,
  });

  final Contact contact;
  final VoidCallback onTap;
  final String? trailingLabel;

  /// Prefer Home bucket for list badges when present; fall back to warmth.
  String _badgeKey() {
    final bucket = contact.homeBucket;
    if (bucket == 'upcoming') return 'upcoming';
    if (bucket == 'overdue' || bucket == 'due') return bucket!;
    return contact.warmth;
  }

  Color _badgeColor(BuildContext context) {
    switch (_badgeKey()) {
      case 'overdue':
      case 'never':
        return const Color(0xFFB42318);
      case 'due':
        return const Color(0xFFB54708);
      case 'upcoming':
        return const Color(0xFF027A48);
      default:
        return Theme.of(context).colorScheme.outline;
    }
  }

  String _badgeText() {
    switch (_badgeKey()) {
      case 'never':
        return 'Never';
      case 'overdue':
        return 'Overdue';
      case 'due':
        return 'Due';
      case 'upcoming':
        return 'Soon';
      case 'warm':
        return 'Warm';
      case 'no_cadence':
        return 'No cadence';
      case 'ok':
        return 'Warm';
      default:
        return contact.warmth;
    }
  }

  @override
  Widget build(BuildContext context) {
    final due = contact.nextDueAt;
    final parts = <String>[];
    if (contact.cadenceDays != null) {
      parts.add('Every ${contact.cadenceDays}d');
    }
    if (contact.howYouKnowThem?.isNotEmpty == true) {
      parts.add(contact.howYouKnowThem!);
    } else if (due != null) {
      parts.add('Due ${DateFormat.MMMd().format(due.toLocal())}');
    } else if (contact.cadenceDays == null) {
      parts.add('No cadence');
    }
    final subtitle = parts.join(' · ');

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      title: Text(
        contact.name,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: _badgeColor(context).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              trailingLabel ?? _badgeText(),
              style: TextStyle(
                color: _badgeColor(context),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
