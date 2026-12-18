import 'package:flutter/material.dart';

import '../models/contact.dart';
import '../services/share_ingest.dart';

/// Name field + selectable contact matches for Share to Ember.
class ShareWhoPicker extends StatelessWidget {
  const ShareWhoPicker({
    super.key,
    required this.personController,
    required this.matches,
    required this.contacts,
    required this.selected,
    required this.onSelect,
  });

  final TextEditingController personController;
  final List<ShareMatch> matches;
  final List<Contact> contacts;
  final Contact? selected;
  final ValueChanged<Contact> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = personController.text.trim();
    final typedMatches = contactsMatchingNameQuery(query, contacts);
    final reasonById = {
      for (final m in matches) m.contact.id: m.reasonLabel,
    };
    final seen = <String>{};
    final rows = <({Contact contact, String subtitle})>[];

    void addRow(Contact contact, String subtitle) {
      if (seen.contains(contact.id)) return;
      seen.add(contact.id);
      rows.add((contact: contact, subtitle: subtitle));
    }

    if (query.isEmpty) {
      for (final m in matches) {
        addRow(m.contact, m.reasonLabel);
      }
    } else {
      for (final c in typedMatches) {
        addRow(
          c,
          reasonById[c.id] ??
              (c.instagramHandle != null && c.instagramHandle!.isNotEmpty
                  ? '@${c.instagramHandle}'
                  : 'In your people'),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Who is this?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: personController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Type a name to find them',
            hintText: 'Search your people',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              query.isEmpty
                  ? 'No close match yet. Type a name to search your people, or create them.'
                  : 'No one named “$query” yet. Create them below, or try another spelling.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else ...[
          const SizedBox(height: 12),
          Text(
            query.isEmpty ? 'Suggested matches' : 'Matching people',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          ...rows.map((row) {
            final isSelected = selected?.id == row.contact.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                selected: isSelected,
                selectedTileColor:
                    theme.colorScheme.primary.withValues(alpha: 0.08),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                  ),
                ),
                title: Text(row.contact.name),
                subtitle: Text(row.subtitle),
                trailing: isSelected
                    ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
                    : null,
                onTap: () => onSelect(row.contact),
              ),
            );
          }),
        ],
      ],
    );
  }
}
