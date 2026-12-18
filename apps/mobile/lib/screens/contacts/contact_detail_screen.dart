import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/contact.dart';
import '../../services/api_client.dart';
import '../../services/contact_photo_picker.dart';
import '../../services/life_update.dart';
import '../../services/reach_out_texts.dart';
import '../../services/sms_launcher.dart';
import '../../state/contacts_state.dart';
import '../../theme/ember_theme.dart';
import '../../theme/warm_copy.dart';
import '../../theme/warmth.dart';
import '../../widgets/ember_loader.dart';
import '../../widgets/glow_avatar.dart';
import '../../widgets/life_update_sheet.dart';
import '../../widgets/life_updates_section.dart';
import '../../widgets/reach_out_chart.dart';
import '../../widgets/reach_out_text_sheet.dart';
import '../../widgets/snooze_sheet.dart';

class ContactDetailScreen extends StatefulWidget {
  const ContactDetailScreen({super.key, required this.contactId});

  final String contactId;

  @override
  State<ContactDetailScreen> createState() => _ContactDetailScreenState();
}

class _ContactDetailScreenState extends State<ContactDetailScreen> {
  Contact? _contact;
  List<ReachOutEvent> _history = [];
  bool _loading = true;
  String? _error;
  bool _pulse = false;
  bool _savingPhoto = false;
  bool _preparingMessage = false;
  bool _helloLoggedVisible = false;
  bool _highlightCadence = false;
  Key _helloBannerKey = UniqueKey();
  DateTime? _previousNextDue;
  DateTime? _updatedNextDue;
  final _photoPicker = ContactPhotoPicker();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _reload({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final state = context.read<ContactsState>();
      final contact = await state.getContact(widget.contactId);
      final history = await state.getReachOuts(widget.contactId);
      if (!mounted) return;
      setState(() {
        _contact = contact;
        _history = history;
        if (!quiet) _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        if (!quiet) _loading = false;
      });
    }
  }

  Future<void> _pulseAvatar() async {
    if (!mounted) return;
    setState(() => _pulse = true);
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _pulse = false);
    });
  }

  /// Reload + pulse + in-page banner so “next nudge” change is obvious.
  Future<void> _celebrateHelloLogged() async {
    final before = _contact?.nextDueAt;
    await _reload();
    await _pulseAvatar();
    if (!mounted) return;
    final after = _contact?.nextDueAt;
    setState(() {
      _previousNextDue = before;
      _updatedNextDue = after;
      _helloBannerKey = UniqueKey();
      _helloLoggedVisible = true;
      _highlightCadence = true;
    });
    // Bring the confirmation + next-due chip into view after the dialog closes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        0,
        duration: EmberTheme.motion,
        curve: EmberTheme.motionCurve,
      );
    });
    Future<void>.delayed(const Duration(milliseconds: 2800), () {
      if (mounted) setState(() => _highlightCadence = false);
    });
    Future<void>.delayed(const Duration(seconds: 8), () {
      if (mounted) setState(() => _helloLoggedVisible = false);
    });
  }

  String _formatDue(DateTime due) => DateFormat.MMMd().format(due.toLocal());

  ReachOutEvent? _latestLifeUpdate() {
    ReachOutEvent? latest;
    for (final event in _history) {
      if (!event.isLifeUpdate) continue;
      if (latest == null || event.contactedAt.isAfter(latest.contactedAt)) {
        latest = event;
      }
    }
    return latest;
  }

  /// Opens Messages with suggested texts, then logs a hello so cadence resets.
  ///
  /// When this person has a life update, suggestions are tied to it (new job,
  /// promotion, etc.) via API drafts with on-device templates as fallback.
  Future<void> _sendMessage() async {
    final contact = _contact;
    if (contact == null || _preparingMessage) return;

    final contacts = context.read<ContactsState>();
    List<ReachOutTextOption>? options;
    String? title;
    String? subtitle;

    final latestUpdate = _latestLifeUpdate();
    if (latestUpdate != null) {
      final parsed = parsedLifeUpdateFromEvent(latestUpdate);
      options = buildLifeUpdateTexts(contact, parsed);
      title =
          'Text about their ${lifeUpdateTypeLabel(parsed.updateType).toLowerCase()}';
      final summary = parsed.summary.trim();
      subtitle = summary.isNotEmpty
          ? 'Based on: $summary'
          : 'Suggestions tied to their latest update.';

      setState(() => _preparingMessage = true);
      try {
        final drafts = await contacts.fetchMessageDrafts(
          widget.contactId,
          summary: summary.isNotEmpty
              ? summary
              : lifeUpdateTypeLabel(parsed.updateType),
          updateType: parsed.updateType,
          company: parsed.company,
          role: parsed.role,
          years: parsed.years,
        );
        if (drafts.options.isNotEmpty) {
          options = drafts.options;
        }
      } catch (_) {
        // Keep local templates when the API is unavailable.
      } finally {
        if (mounted) setState(() => _preparingMessage = false);
      }
    }

    if (!mounted) return;
    final result = await showReachOutTextSheet(
      context,
      contact: contact,
      options: options,
      title: title,
      subtitle: subtitle,
    );
    if (!mounted) return;
    if (result.action == ReachOutTextAction.dismissed) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await contacts.logReachOut(
        widget.contactId,
        note: result.body?.trim().isNotEmpty == true ? result.body!.trim() : null,
      );
      await _celebrateHelloLogged();
      if (!mounted) return;
      if (result.action == ReachOutTextAction.sent &&
          result.smsOutcome == SmsLaunchOutcome.copiedNoPhone) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Text copied. Add a phone for ${contact.name} anytime.',
            ),
          ),
        );
      } else if (result.action == ReachOutTextAction.sent) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Messages opened for ${contact.name}.'),
          ),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _logReachOut() async {
    final contact = _contact;
    final note = await showDialog<String?>(
      context: context,
      builder: (ctx) => _ReachOutNoteDialog(
        cadenceDays: contact?.cadenceDays,
      ),
    );
    if (note == null || !mounted) return;
    final contacts = context.read<ContactsState>();
    try {
      await contacts.logReachOut(
        widget.contactId,
        note: note.isEmpty ? null : note,
      );
      await _celebrateHelloLogged();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _snooze() async {
    final days = await showSnoozeSheet(context);
    if (days == null || !mounted) return;
    try {
      await context.read<ContactsState>().snooze(widget.contactId, days);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Okay. I\'ll nudge you ${snoozeLabel(days)}.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _addLifeUpdate() async {
    final contact = _contact;
    if (contact == null) return;
    final draft = await showLifeUpdateSheet(context, contact: contact);
    if (draft == null || !mounted) return;

    final contacts = context.read<ContactsState>();
    final messenger = ScaffoldMessenger.of(context);

    try {
      await contacts.addLifeUpdate(
        widget.contactId,
        summary: draft.summary,
        updateType: draft.updateType,
        sourceUrl: draft.sourceUrl,
        imageData: draft.imageData,
      );
      await _reload(quiet: true);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Update saved on their timeline.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not save that update. $e')),
      );
    }
  }

  Future<void> _archiveToggle() async {
    final c = _contact!;
    final contacts = context.read<ContactsState>();
    if (c.isArchived) {
      await contacts.restore(widget.contactId);
    } else {
      await contacts.archive(widget.contactId);
    }
    await _reload();
  }

  Future<void> _pickOrClearPhoto() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            if (_contact?.photoData != null)
              ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;

    setState(() => _savingPhoto = true);
    try {
      if (action == 'remove') {
        final updated = await context.read<ContactsState>().updateContact(
              widget.contactId,
              {'photoData': null},
            );
        if (!mounted) return;
        setState(() => _contact = updated);
        return;
      }

      final source =
          action == 'camera' ? ImageSource.camera : ImageSource.gallery;
      final encoded = await _photoPicker.pick(source: source, context: context);
      if (encoded == null || !mounted) return;

      final updated = await context.read<ContactsState>().updateContact(
            widget.contactId,
            {'photoData': encoded},
          );
      if (!mounted) return;
      setState(() => _contact = updated);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    } finally {
      if (mounted) setState(() => _savingPhoto = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this person?'),
        content: const Text(
          'This removes them and the notes you have kept. This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Remove',
              style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<ContactsState>().deleteContact(widget.contactId);
    if (!mounted) return;
    context.go('/contacts');
  }

  @override
  Widget build(BuildContext context) {
    final c = _contact;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(c?.name ?? 'Someone'),
        actions: [
          if (c != null)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                // Edit is a nested route; this State stays mounted underneath.
                // Reload after return so cadenceDays / chips are not stale.
                final updated = await context.push<Contact>(
                  '/contacts/${widget.contactId}/edit',
                );
                if (!mounted) return;
                if (updated != null) {
                  setState(() => _contact = updated);
                }
                await _reload();
              },
            ),
        ],
      ),
      body: _loading && c == null
          ? const Center(child: EmberLoader(size: 56))
          : _error != null && c == null
              ? Center(child: Text(_error!))
              : RefreshIndicator(
                  onRefresh: () => _reload(),
                  child: ListView(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    children: [
                      Center(
                        child: GestureDetector(
                          onTap: _savingPhoto ? null : _pickOrClearPhoto,
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              GlowAvatar(
                                name: c!.name,
                                warmth: glowWarmthFor(
                                  warmth: c.warmth,
                                  homeBucket: c.homeBucket,
                                ),
                                photoData: c.photoData,
                                size: 84,
                                pulse: _pulse,
                              ),
                              if (_savingPhoto)
                                const Positioned.fill(
                                  child: Center(child: EmberLoader(size: 28)),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: theme.colorScheme.surface,
                                    border: Border.all(
                                      color: theme.colorScheme.outlineVariant,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.photo_camera_outlined,
                                    size: 16,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton(
                          onPressed: _savingPhoto ? null : _pickOrClearPhoto,
                          child: Text(
                            c.photoData == null ? 'Add a photo' : 'Change photo',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: Text(c.name, style: theme.textTheme.headlineSmall),
                      ),
                      const SizedBox(height: 4),
                      Center(
                        child: AnimatedDefaultTextStyle(
                          duration: EmberTheme.motion,
                          curve: EmberTheme.motionCurve,
                          style: (theme.textTheme.bodySmall ?? const TextStyle())
                              .copyWith(
                            color: _highlightCadence
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight:
                                _highlightCadence ? FontWeight.w600 : FontWeight.w400,
                          ),
                          child: Text(lastTalkedNote(c)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: AnimatedSwitcher(
                          duration: EmberTheme.motion,
                          switchInCurve: EmberTheme.motionCurve,
                          child: Text(
                            suggestedNudge(c),
                            key: ValueKey(suggestedNudge(c)),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                      AnimatedSize(
                        duration: EmberTheme.motion,
                        curve: EmberTheme.motionCurve,
                        child: _helloLoggedVisible
                            ? Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: _HelloLoggedBanner(
                                  key: _helloBannerKey,
                                  previousNextDue: _previousNextDue,
                                  updatedNextDue: _updatedNextDue,
                                  cadenceDays: c.cadenceDays,
                                  highlight: _highlightCadence,
                                  formatDue: _formatDue,
                                  relativeUntil: timeUntilReachOut(c),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 20),
                      if (!c.isArchived) ...[
                        FilledButton.icon(
                          onPressed: _preparingMessage ? null : _sendMessage,
                          icon: _preparingMessage
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.sms_outlined),
                          label: Text(
                            _preparingMessage
                                ? 'Writing drafts…'
                                : 'Send a message',
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.tonalIcon(
                          onPressed: _logReachOut,
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('We already talked'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: c.cadenceDays == null ? null : _snooze,
                          child: const Text('Remind me later'),
                        ),
                        const SizedBox(height: 20),
                      ],
                      if (c.howYouKnowThem?.isNotEmpty == true) ...[
                        Text('How you know them', style: theme.textTheme.labelLarge),
                        const SizedBox(height: 4),
                        Text(c.howYouKnowThem!, style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 16),
                      ],
                      if (c.notes?.isNotEmpty == true) ...[
                        Text('Notes', style: theme.textTheme.labelLarge),
                        const SizedBox(height: 4),
                        Text(c.notes!, style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 16),
                      ],
                      _ContactFacts(
                        contact: c,
                        highlightNextHello: _highlightCadence,
                      ),
                      const SizedBox(height: 20),
                      LifeUpdatesSection(
                        events: _history,
                        onAdd: _addLifeUpdate,
                        canAdd: !c.isArchived,
                      ),
                      const SizedBox(height: 20),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _archiveToggle,
                        child: Text(c.isArchived ? 'Bring them back' : 'Move to archive'),
                      ),
                      TextButton(
                        onPressed: _delete,
                        child: Text(
                          'Remove this person',
                          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('Hellos and reminders', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      ReachOutChart(events: _history),
                    ],
                  ),
                ),
    );
  }

}

/// Plain-language facts under the nudge — not a pile of cryptic chips.
class _ContactFacts extends StatelessWidget {
  const _ContactFacts({
    required this.contact,
    this.highlightNextHello = false,
  });

  final Contact contact;
  final bool highlightNextHello;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final channel = preferredChannelLabel(contact.preferredChannel);
    final rhythm = cadenceRhythmLabel(contact.cadenceDays);
    final nextHello = nextHelloLabel(contact);
    final hasIg = contact.instagramHandle?.trim().isNotEmpty == true;
    final hasLinkedIn = contact.linkedinUrl?.trim().isNotEmpty == true;
    final rows = <({String label, String value})>[
      if (channel != null) (label: 'Say hi by', value: channel),
      if (rhythm != null) (label: 'Remind me', value: rhythm),
      if (nextHello != null) (label: 'Next hello', value: nextHello),
      if (rhythm == null && contact.cadenceDays == null)
        (label: 'Remind me', value: 'Whenever feels right'),
    ];

    if (rows.isEmpty && !hasIg && !hasLinkedIn) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows) ...[
          _FactRow(
            label: row.label,
            value: row.value,
            highlight: highlightNextHello && row.label == 'Next hello',
          ),
          const SizedBox(height: 8),
        ],
        if (hasIg || hasLinkedIn) ...[
          if (rows.isNotEmpty) const SizedBox(height: 4),
          Text(
            'Profiles',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (hasIg)
                ActionChip(
                  avatar: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: Text('@${contact.instagramHandle!.trim()}'),
                  onPressed: () => _openUrl(
                    'https://www.instagram.com/${contact.instagramHandle!.trim()}/',
                  ),
                ),
              if (hasLinkedIn)
                ActionChip(
                  avatar: const Icon(Icons.work_outline, size: 18),
                  label: const Text('LinkedIn'),
                  onPressed: () => _openUrl(contact.linkedinUrl!.trim()),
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

class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedContainer(
      duration: EmberTheme.motion,
      curve: EmberTheme.motionCurve,
      padding: highlight
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6)
          : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: highlight
            ? theme.colorScheme.primaryContainer
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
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
                color: highlight
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurface,
              ),
              child: Text(value),
            ),
          ),
        ],
      ),
    );
  }
}

class _HelloLoggedBanner extends StatelessWidget {
  const _HelloLoggedBanner({
    super.key,
    required this.previousNextDue,
    required this.updatedNextDue,
    required this.cadenceDays,
    required this.highlight,
    required this.formatDue,
    required this.relativeUntil,
  });

  final DateTime? previousNextDue;
  final DateTime? updatedNextDue;
  final int? cadenceDays;
  final bool highlight;
  final String Function(DateTime) formatDue;
  final String relativeUntil;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nextLine = _nextLine();

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 10),
            child: child,
          ),
        );
      },
      child: AnimatedContainer(
        duration: EmberTheme.motion,
        curve: EmberTheme.motionCurve,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: highlight
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlight
                ? theme.colorScheme.primary.withValues(alpha: 0.45)
                : theme.colorScheme.outlineVariant,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.check_circle,
              color: theme.colorScheme.primary,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hello noted',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    nextLine,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _nextLine() {
    final updated = updatedNextDue;
    final previous = previousNextDue;
    if (updated != null &&
        previous != null &&
        !_sameDay(previous, updated)) {
      return 'Next nudge moved from ${formatDue(previous)} → ${formatDue(updated)}';
    }
    if (updated != null) {
      final relative = relativeUntil.isEmpty ? '' : ' ($relativeUntil)';
      return 'Next nudge is ${formatDue(updated)}$relative';
    }
    if (cadenceDays != null) {
      return 'Next nudge resets to every $cadenceDays days from today';
    }
    return 'Last hello updated to today';
  }

  bool _sameDay(DateTime a, DateTime b) {
    final al = a.toLocal();
    final bl = b.toLocal();
    return al.year == bl.year && al.month == bl.month && al.day == bl.day;
  }
}

class _ReachOutNoteDialog extends StatefulWidget {
  const _ReachOutNoteDialog({this.cadenceDays});

  final int? cadenceDays;

  @override
  State<_ReachOutNoteDialog> createState() => _ReachOutNoteDialogState();
}

class _ReachOutNoteDialogState extends State<_ReachOutNoteDialog> {
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cadence = widget.cadenceDays;
    final explanation = cadence == null
        ? 'This marks today as your last hello with them.'
        : 'This marks today as your last hello and moves the next nudge '
            '$cadence days out.';

    return AlertDialog(
      title: const Text('We talked'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            explanation,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(
              labelText: 'A note, if you like',
            ),
            maxLines: 3,
            onSubmitted: (v) => Navigator.pop(context, v.trim()),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _noteCtrl.text.trim()),
          child: const Text('Save hello'),
        ),
      ],
    );
  }
}
