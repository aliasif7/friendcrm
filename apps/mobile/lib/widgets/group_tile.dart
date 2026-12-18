import 'package:flutter/material.dart';

import '../models/contact_group.dart';
import '../theme/warmth.dart';
import 'glow_avatar.dart';

class GroupTile extends StatelessWidget {
  const GroupTile({
    super.key,
    required this.group,
    required this.onTap,
    this.trailingLabel,
  });

  final ContactGroup group;
  final VoidCallback onTap;
  final String? trailingLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glow = glowWarmthFor(warmth: group.warmth, homeBucket: group.homeBucket);
    final count = group.memberCount;
    final membersLabel = count == 0
        ? 'No people yet'
        : count == 1
            ? '1 person'
            : '$count people';
    final nudge = trailingLabel ?? _nudge(group);

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
          child: Row(
            children: [
              GlowAvatar(
                name: group.name,
                warmth: glow,
                size: 48,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(group.name, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      membersLabel,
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
              Icon(
                Icons.groups_outlined,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _nudge(ContactGroup group) {
    if (group.cadenceDays == null) {
      return 'No reminder set — message whenever it feels right';
    }
    if (group.homeBucket == 'overdue' || group.warmth == 'never') {
      return "It's time to message this group";
    }
    if (group.homeBucket == 'due' || group.warmth == 'due') {
      return 'A good moment to check in with the group';
    }
    if (group.homeBucket == 'upcoming') {
      return 'A group check-in soon would be lovely';
    }
    return 'Group connection feels steady';
  }
}
