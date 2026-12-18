import 'package:flutter/material.dart';

import '../models/contact.dart';
import '../services/life_update.dart';

/// Result of the "Add an update" sheet before the message drafts open.
class LifeUpdateDraft {
  const LifeUpdateDraft({
    required this.parsed,
    required this.summary,
    required this.updateType,
    this.sourceUrl,
  });

  final ParsedLifeUpdate parsed;
  final String summary;
  final String updateType;
  final String? sourceUrl;
}

/// Paste or type a life update for [contact]. Returns null if dismissed.
Future<LifeUpdateDraft?> showLifeUpdateSheet(
  BuildContext context, {
  required Contact contact,
}) {
  return showModalBottomSheet<LifeUpdateDraft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _LifeUpdateSheet(contact: contact),
  );
}

class _LifeUpdateSheet extends StatefulWidget {
  const _LifeUpdateSheet({required this.contact});

  final Contact contact;

  @override
  State<_LifeUpdateSheet> createState() => _LifeUpdateSheetState();
}

class _LifeUpdateSheetState extends State<_LifeUpdateSheet> {
  final _paste = TextEditingController();
  final _summary = TextEditingController();
  ParsedLifeUpdate _parsed = parseLifeUpdatePaste('');
  String _type = 'other';
  bool _summaryIsAuto = true;

  @override
  void initState() {
    super.initState();
    _summary.text = _parsed.summary;
    _paste.addListener(_syncFromPaste);
  }

  void _syncFromPaste() {
    final next = parseLifeUpdatePaste(_paste.text);
    final summary = next.summary;
    final shouldFillSummary = _summaryIsAuto;
    setState(() {
      _parsed = next;
      _type = next.updateType;
    });
    // Avoid mutating another TextEditingController inside setState / a
    // sibling controller listener (can assert / crash on iOS Simulator).
    if (shouldFillSummary && _summary.text != summary) {
      _summary.value = TextEditingValue(
        text: summary,
        selection: TextSelection.collapsed(offset: summary.length),
      );
    }
  }

  @override
  void dispose() {
    _paste.removeListener(_syncFromPaste);
    _paste.dispose();
    _summary.dispose();
    super.dispose();
  }

  void _save() {
    final summary = _summary.text.trim();
    if (summary.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final source = _parsed.sourceUrl ?? extractSourceUrl(_paste.text);
    Navigator.of(context).pop(
      LifeUpdateDraft(
        parsed: ParsedLifeUpdate(
          updateType: _type,
          summary: summary,
          sourceUrl: source,
          company: _parsed.company,
          role: _parsed.role,
          years: _parsed.years,
        ),
        summary: summary,
        updateType: _type,
        sourceUrl: source,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final name = widget.contact.name;
    final canSave = _summary.text.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add an update for $name',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Career news, a trip, or anything else — the one-line summary is what Ember keeps '
                '(e.g. Went to Bali).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _paste,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Paste or type the update',
                  alignLabelWithHint: true,
                  hintText: 'Jordan started a new position as PM at Stripe',
                ),
              ),
              const SizedBox(height: 12),
              Text('What kind of news?', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final type in lifeUpdateTypes)
                    ChoiceChip(
                      label: Text(lifeUpdateTypeLabel(type)),
                      selected: _type == type,
                      onSelected: (_) => setState(() => _type = type),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _summary,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'One-line summary',
                ),
                onChanged: (_) {
                  _summaryIsAuto = false;
                  setState(() {});
                },
              ),
              if (_parsed.sourceUrl != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Link noted',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: canSave ? _save : null,
                child: const Text('Save update'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
