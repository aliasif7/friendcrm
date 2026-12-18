import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/contact.dart';
import '../theme/ember_theme.dart';
import '../theme/warm_copy.dart';

/// Grouped, labeled facts for staying in touch.
class ContactFacts extends StatelessWidget {
  const ContactFacts({
    super.key,
    required this.contact,
    this.highlightNextHello = false,
  });

  final Contact contact;
  final bool highlightNextHello;

  @override
  Widget build(BuildContext context) {
    final rhythm = cadenceRhythmLabel(contact.cadenceDays);
    final nextReminder = nextHelloLabel(contact);
    final hasIg = contact.instagramHandle?.trim().isNotEmpty == true;
    final hasLinkedIn = contact.linkedinUrl?.trim().isNotEmpty == true;
    final stayRows = <_FactSpec>[
      _FactSpec(label: 'Status', value: contactStatusLabel(contact)),
      _FactSpec(label: 'Last talked', value: lastHelloLabel(contact)),
      if (nextReminder != null)
        _FactSpec(
          label: 'Next reminder',
          value: nextReminder,
          highlight: highlightNextHello,
        ),
      _FactSpec(
        label: 'Remind me',
        value: rhythm ?? 'Whenever feels right',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FactGroup(title: 'Stay in touch', rows: stayRows),
        if (hasIg || hasLinkedIn) ...[
          const SizedBox(height: 12),
          _FactGroup(
            title: 'Profiles',
            rows: [
              if (hasIg)
                _FactSpec(
                  value: '@${contact.instagramHandle!.trim()}',
                  icon: FontAwesomeIcons.instagram,
                  iconColor: const Color(0xFFE1306C),
                  onTap: () => _openUrl(
                    'https://www.instagram.com/${contact.instagramHandle!.trim()}/',
                  ),
                ),
              if (hasLinkedIn)
                _FactSpec(
                  value: 'LinkedIn',
                  icon: FontAwesomeIcons.linkedin,
                  iconColor: const Color(0xFF0A66C2),
                  onTap: () => _openUrl(contact.linkedinUrl!.trim()),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _openUrl(String raw) async {
    final uri = Uri.tryParse(raw);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

class _FactSpec {
  const _FactSpec({
    this.label,
    required this.value,
    this.highlight = false,
    this.onTap,
    this.icon,
    this.iconColor,
  });

  final String? label;
  final String value;
  final bool highlight;
  final VoidCallback? onTap;
  final FaIconData? icon;
  final Color? iconColor;
}

class _FactGroup extends StatelessWidget {
  const _FactGroup({required this.title, required this.rows});

  final String title;
  final List<_FactSpec> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    color: theme.colorScheme.outlineVariant,
                  ),
                _FactRow(spec: rows[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({required this.spec});

  final _FactSpec spec;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final highlight = spec.highlight;
    final valueColor = spec.onTap != null
        ? theme.colorScheme.primary
        : highlight
            ? theme.colorScheme.onPrimaryContainer
            : theme.colorScheme.onSurface;
    final row = AnimatedContainer(
      duration: EmberTheme.motion,
      curve: EmberTheme.motionCurve,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: highlight ? theme.colorScheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (spec.icon != null) ...[
            FaIcon(
              spec.icon,
              size: 20,
              color: spec.iconColor ?? theme.colorScheme.onSurface,
            ),
            const SizedBox(width: 12),
          ] else if (spec.label != null)
            SizedBox(
              width: 118,
              child: Text(
                spec.label!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: highlight
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          Expanded(
            child: AnimatedDefaultTextStyle(
              duration: EmberTheme.motion,
              curve: EmberTheme.motionCurve,
              style: (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                color: valueColor,
              ),
              child: Text(spec.value),
            ),
          ),
          if (spec.onTap != null)
            Icon(
              Icons.chevron_right,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
        ],
      ),
    );

    if (spec.onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: spec.onTap,
        borderRadius: BorderRadius.circular(13),
        child: row,
      ),
    );
  }
}
