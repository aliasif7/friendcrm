import 'package:flutter/material.dart';

import '../models/contact.dart';
import '../services/reach_out_texts.dart';
import '../services/sms_launcher.dart';

/// What the Home reach-out sheet decided to do.
enum ReachOutTextAction {
  /// Opened Messages (or copied) with a chosen body; caller should log reach-out.
  sent,

  /// User marked that they already reached out, without SMS.
  markedOnly,

  /// Dismissed with no action.
  dismissed,
}

class ReachOutTextResult {
  const ReachOutTextResult({required this.action, this.body, this.smsOutcome});

  final ReachOutTextAction action;
  final String? body;
  final SmsLaunchOutcome? smsOutcome;
}

/// Bottom sheet: pick a default text, optionally edit, then open Messages.
Future<ReachOutTextResult> showReachOutTextSheet(
  BuildContext context, {
  required Contact contact,
  List<ReachOutTextOption>? options,
  String? title,
  String? subtitle,
  Future<SmsLaunchResult> Function({
    required String? phone,
    required String body,
  })?
  sendSms,
}) async {
  final texts = options ?? buildReachOutTexts(contact);
  final result = await showModalBottomSheet<ReachOutTextResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      return _ReachOutTextSheet(
        contact: contact,
        options: texts,
        title: title,
        subtitle: subtitle,
        sendSms:
            sendSms ??
            ({required phone, required body}) =>
                openSmsComposer(phone: phone, body: body),
      );
    },
  );
  return result ??
      const ReachOutTextResult(action: ReachOutTextAction.dismissed);
}

class _ReachOutTextSheet extends StatefulWidget {
  const _ReachOutTextSheet({
    required this.contact,
    required this.options,
    required this.sendSms,
    this.title,
    this.subtitle,
  });

  final Contact contact;
  final List<ReachOutTextOption> options;
  final String? title;
  final String? subtitle;
  final Future<SmsLaunchResult> Function({
    required String? phone,
    required String body,
  })
  sendSms;

  @override
  State<_ReachOutTextSheet> createState() => _ReachOutTextSheetState();
}

class _ReachOutTextSheetState extends State<_ReachOutTextSheet> {
  late final TextEditingController _body;
  bool _busy = false;
  String? _hint;

  bool get _hasPhone => sanitizePhoneForSms(widget.contact.phone) != null;

  @override
  void initState() {
    super.initState();
    final first = widget.options.isNotEmpty ? widget.options.first : null;
    _body = TextEditingController(text: first?.body ?? '');
    if (!_hasPhone) {
      _hint = 'No phone on file. You can still copy the text.';
    }
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  void _select(ReachOutTextOption option) {
    setState(() {
      _body.text = option.body;
      _body.selection = TextSelection.collapsed(offset: option.body.length);
    });
  }

  Future<void> _send() async {
    final text = _body.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    final result = await widget.sendSms(
      phone: widget.contact.phone,
      body: text,
    );
    if (!mounted) return;
    if (result.outcome == SmsLaunchOutcome.failed) {
      setState(() {
        _busy = false;
        _hint = result.detail ?? 'Could not open Messages just now.';
      });
      return;
    }
    Navigator.of(context).pop(
      ReachOutTextResult(
        action: ReachOutTextAction.sent,
        body: text,
        smsOutcome: result.outcome,
      ),
    );
  }

  void _markOnly() {
    if (_busy) return;
    Navigator.of(
      context,
    ).pop(const ReachOutTextResult(action: ReachOutTextAction.markedOnly));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = widget.contact.name;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final cta = _hasPhone ? 'Open Messages' : 'Copy text';
    final heading = widget.title ?? 'Say hi to $name';
    final support =
        widget.subtitle ??
        'Pick a starter, tweak it if you want, then send from Messages.';

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(heading, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                support,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              ...widget.options.map((option) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    key: ValueKey('reach-out-option-${option.id}'),
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _select(option),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              option.label,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              option.body,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 8),
              Text('Your message', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('reach-out-message-field'),
                controller: _body,
                minLines: 3,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Edit this text, or write your own',
                  filled: true,
                  fillColor: theme.scaffoldBackgroundColor,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.55,
                      ),
                      width: 1.4,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: theme.colorScheme.primary,
                      width: 1.8,
                    ),
                  ),
                ),
              ),
              if (_hint != null) ...[
                const SizedBox(height: 8),
                Text(
                  _hint!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(onPressed: _busy ? null : _send, child: Text(cta)),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : _markOnly,
                child: const Text('Already reached out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
