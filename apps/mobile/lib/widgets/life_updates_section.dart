import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/contact.dart';
import '../services/life_update.dart';

/// Contact-view timeline of life updates (manual, LinkedIn, Instagram).
class LifeUpdatesSection extends StatelessWidget {
  const LifeUpdatesSection({
    super.key,
    required this.events,
    required this.onAdd,
    this.onDelete,
    this.canAdd = true,
  });

  final List<ReachOutEvent> events;
  final VoidCallback onAdd;
  final ValueChanged<ReachOutEvent>? onDelete;
  final bool canAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final updates = events.where((e) => e.isLifeUpdate).toList()
      ..sort((a, b) => b.contactedAt.compareTo(a.contactedAt));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Updates', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'News you saved — typed in, photo attached, or shared from LinkedIn or Instagram.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (canAdd) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: Text(
              updates.isEmpty ? 'Add an update' : 'Add another update',
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (updates.isEmpty)
          const _EmptyUpdates()
        else
          ...updates.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _UpdateTile(
                event: e,
                onDelete: onDelete == null ? null : () => onDelete!(e),
              ),
            ),
          ),
      ],
    );
  }
}

class _EmptyUpdates extends StatelessWidget {
  const _EmptyUpdates();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No updates yet',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Log a status change with the button above, or share a LinkedIn / Instagram post into Ember.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdateTile extends StatelessWidget {
  const _UpdateTile({required this.event, this.onDelete});

  final ReachOutEvent event;
  final VoidCallback? onDelete;

  Future<void> _openSource() async {
    final raw = event.sourceUrl?.trim();
    if (raw == null || raw.isEmpty) return;
    final uri = Uri.tryParse(raw);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final source = lifeUpdateSourceFromUrl(event.sourceUrl);
    final sourceLabel = lifeUpdateSourceLabel(source);
    final typeLabel = lifeUpdateTypeLabel(event.updateType ?? 'other');
    final summary = event.note?.trim().isNotEmpty == true
        ? event.note!.trim()
        : typeLabel;
    final date = DateFormat.yMMMd().format(event.contactedAt.toLocal());
    final hasLink = event.sourceUrl?.trim().isNotEmpty == true;
    final imageBytes = _decodeImage(event.imageData);

    final (IconData icon, Color accent) = switch (source) {
      LifeUpdateSource.linkedin => (
          Icons.work_outline,
          theme.colorScheme.tertiary,
        ),
      LifeUpdateSource.instagram => (
          Icons.photo_camera_outlined,
          theme.colorScheme.secondary,
        ),
      LifeUpdateSource.manual => (
          Icons.edit_note_outlined,
          theme.colorScheme.primary,
        ),
    };

    return Material(
      color: theme.colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: hasLink
            ? _openSource
            : imageBytes != null
                ? () => _showImage(context, imageBytes)
                : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (imageBytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    imageBytes,
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                  ),
                )
              else
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: 0.14),
                  ),
                  child: Icon(icon, size: 22, color: accent),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(summary, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _SourceBadge(label: sourceLabel, color: accent),
                        Text(
                          imageBytes != null ? date : '$typeLabel · $date',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (imageBytes != null)
                          Icon(
                            Icons.image_outlined,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        if (hasLink)
                          Icon(
                            Icons.open_in_new,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  key: ValueKey('delete-update-${event.id}'),
                  tooltip: 'Delete update',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Uint8List? _decodeImage(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    try {
      return base64Decode(trimmed);
    } catch (_) {
      return null;
    }
  }

  void _showImage(BuildContext context, Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return Dialog(
          insetPadding: const EdgeInsets.all(20),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: InteractiveViewer(
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
          ),
        );
      },
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
