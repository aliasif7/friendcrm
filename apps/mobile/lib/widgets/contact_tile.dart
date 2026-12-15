import 'package:flutter/material.dart';

import '../models/contact.dart';
import '../theme/warm_copy.dart';
import '../theme/warmth.dart';
import 'glow_avatar.dart';

class ContactTile extends StatelessWidget {
  const ContactTile({
    super.key,
    required this.contact,
    required this.onTap,
    this.trailingLabel,
    this.pulse = false,
    this.onReachedOut,
    this.onSnooze,
  });

  final Contact contact;
  final VoidCallback onTap;
  final String? trailingLabel;
  final bool pulse;

  /// One-tap log reach-out (Home). When set, shows a check action.
  final VoidCallback? onReachedOut;

  /// One-tap open defer picker (Home). When set, shows a later action.
  final VoidCallback? onSnooze;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glow = glowWarmthFor(warmth: contact.warmth, homeBucket: contact.homeBucket);
    final note = lastTalkedNote(contact);
    final nudge = trailingLabel ?? suggestedNudge(contact);
    final showQuick = onReachedOut != null || onSnooze != null;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              GlowAvatar(
                name: contact.name,
                warmth: glow,
                photoData: contact.photoData,
                pulse: pulse,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.name,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      nudge,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              if (showQuick) ...[
                if (onReachedOut != null)
                  IconButton(
                    tooltip: 'Reached out',
                    onPressed: onReachedOut,
                    icon: const Icon(Icons.check_circle_outline),
                  ),
                if (onSnooze != null)
                  IconButton(
                    tooltip: 'Remind me later',
                    onPressed: onSnooze,
                    icon: const Icon(Icons.schedule_outlined),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
