import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/device_contact_candidate.dart';
import '../../services/contact_import_matcher.dart';
import '../../services/device_contacts_service.dart';
import '../../state/contacts_state.dart';
import '../../theme/ember_theme.dart';
import '../../widgets/ember_loader.dart';
import '../../widgets/same_person_dialog.dart';

/// Pick people from the phone book via the OS picker and bring them into Ember.
///
/// Every "add from phone" opens the full system phone book again — never a
/// leftover in-app list filtered by prior limited Contacts authorization.
class ImportContactsScreen extends StatefulWidget {
  const ImportContactsScreen({
    super.key,
    this.deviceContacts,
  });

  final DeviceContactsService? deviceContacts;

  @override
  State<ImportContactsScreen> createState() => _ImportContactsScreenState();
}

class _ImportContactsScreenState extends State<ImportContactsScreen> {
  late final DeviceContactsService _deviceContacts =
      widget.deviceContacts ?? DeviceContactsService();

  final _staged = <DeviceContactCandidate>[];
  final _stagedIds = <String>{};

  bool _booting = true;
  bool _picking = false;
  bool _importing = false;
  String? _error;
  ExistingContactIndex _index = ExistingContactIndex();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepareAndPick());
  }

  Future<void> _refreshEmberIndex() async {
    final contactsState = context.read<ContactsState>();
    await Future.wait([
      contactsState.refreshContacts(),
      contactsState.refreshContacts(status: 'archived'),
    ]);
    if (!mounted) return;
    _index = ExistingContactIndex.fromContacts([
      ...contactsState.active,
      ...contactsState.archived,
    ]);
  }

  Future<void> _prepareAndPick() async {
    setState(() {
      _booting = true;
      _error = null;
    });

    if (!_deviceContacts.isSupported) {
      setState(() => _booting = false);
      return;
    }

    try {
      await _refreshEmberIndex();
      if (!mounted) return;
      setState(() => _booting = false);
      await _pickMore(autoOpened: true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Something got in the way of reading your phone book.';
        _booting = false;
      });
    }
  }

  Future<void> _pickMore({bool autoOpened = false}) async {
    if (_picking || _importing) return;
    setState(() {
      _picking = true;
      _error = null;
    });

    try {
      final picked = await _deviceContacts.pickFromPhoneBook();
      if (!mounted) return;

      if (picked.isEmpty) {
        // User cancelled the system picker.
        setState(() => _picking = false);
        return;
      }

      var added = 0;
      var already = 0;
      var duplicates = 0;
      var possibleMatches = 0;
      for (final candidate in picked) {
        if (_index.isNameOnlyDuplicate(candidate)) {
          already++;
          continue;
        }
        if (_stagedIds.contains(candidate.id)) {
          duplicates++;
          continue;
        }
        if (_index.findDetailMatch(
              phone: candidate.phone,
              email: candidate.email,
            ) !=
            null) {
          possibleMatches++;
        }
        _staged.add(candidate);
        _stagedIds.add(candidate.id);
        added++;
      }

      setState(() => _picking = false);

      if (!mounted) return;
      final parts = <String>[];
      if (added > 0) {
        parts.add(
          added == 1 ? 'Added 1 person to bring in' : 'Added $added people to bring in',
        );
      }
      if (possibleMatches > 0) {
        parts.add(
          possibleMatches == 1
              ? '1 may already be in Ember. We will ask before saving'
              : '$possibleMatches may already be in Ember. We will ask before saving',
        );
      }
      if (already > 0) {
        parts.add(
          already == 1
              ? '1 was already in Ember'
              : '$already were already in Ember',
        );
      }
      if (duplicates > 0) {
        parts.add(
          duplicates == 1 ? '1 was already chosen' : '$duplicates were already chosen',
        );
      }
      if (parts.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(parts.join(' · '))),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _picking = false;
        _error = autoOpened
            ? 'Could not open your phone book. Try again.'
            : 'Could not open your phone book just now.';
      });
    }
  }

  void _removeStaged(DeviceContactCandidate candidate) {
    setState(() {
      _staged.removeWhere((c) => c.id == candidate.id);
      _stagedIds.remove(candidate.id);
    });
  }

  Future<void> _importSelected() async {
    if (_staged.isEmpty || _importing) return;

    setState(() {
      _importing = true;
      _error = null;
    });

    try {
      await _refreshEmberIndex();
      if (!mounted) return;

      final contactsState = context.read<ContactsState>();
      final broughtIn = <String>[];
      var failures = 0;
      var skipped = 0;
      var merged = 0;

      for (final candidate in List.of(_staged)) {
        if (_index.isNameOnlyDuplicate(candidate)) {
          skipped++;
          continue;
        }

        final body = emberBodyFromDeviceContact(candidate);
        final match = _index.findDetailMatch(
          phone: candidate.phone,
          email: candidate.email,
        );

        if (match != null) {
          final choice = await showSamePersonConfirmDialog(
            context: context,
            incomingName: candidate.name,
            match: match,
          );
          if (!mounted) return;
          if (choice == null) {
            skipped++;
            continue;
          }
          if (choice == SamePersonChoice.samePerson) {
            try {
              final patch = mergeIncomingIntoExisting(match.contact, body);
              if (patch.isNotEmpty) {
                final updated =
                    await contactsState.updateContact(match.contact.id, patch);
                _index.rememberImported(
                  name: updated.name,
                  phone: updated.phone,
                  email: updated.email,
                  asContact: updated,
                );
              } else {
                _index.rememberImported(
                  name: match.contact.name,
                  phone: match.contact.phone,
                  email: match.contact.email,
                  asContact: match.contact,
                );
              }
              merged++;
              broughtIn.add(match.contact.name);
            } catch (_) {
              failures++;
            }
            continue;
          }
          // Different people — fall through to create.
        }

        try {
          final contact =
              await contactsState.createContact(body, refreshLists: false);
          broughtIn.add(contact.name);
          _index.rememberImported(
            name: contact.name,
            phone: contact.phone,
            email: contact.email,
            asContact: contact,
          );
        } catch (_) {
          failures++;
        }
      }

      if (broughtIn.isNotEmpty) {
        await Future.wait([
          contactsState.refreshHome(),
          contactsState.refreshContacts(),
        ]);
      }
      if (!mounted) return;

      if (broughtIn.isEmpty) {
        setState(() {
          _error = failures == 0 && skipped > 0
              ? 'Those people are already in Ember.'
              : 'Could not bring those people in just now. Try again in a moment.';
          _importing = false;
        });
        return;
      }

      final parts = <String>[];
      if (merged > 0 && merged == broughtIn.length) {
        parts.add(
          merged == 1
              ? 'Kept ${broughtIn.first} as one person'
              : 'Kept $merged people as matches already in Ember',
        );
      } else if (broughtIn.length == 1) {
        parts.add('Brought ${broughtIn.first} into Ember');
      } else {
        parts.add('Brought ${broughtIn.length} people into Ember');
      }
      if (failures > 0) {
        parts.add('a few could not be added');
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(parts.join(' · '))),
      );
      if (context.canPop()) {
        context.pop(broughtIn.length);
      } else {
        context.go('/contacts');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not finish bringing everyone in. Try again in a moment.';
        _importing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;

    return Scaffold(
      appBar: AppBar(title: const Text('From your phone')),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: 0.08),
              theme.scaffoldBackgroundColor.withValues(alpha: 0),
            ],
            stops: const [0, 0.28],
          ),
        ),
        child: _buildBody(theme),
      ),
      bottomNavigationBar: !_booting && _deviceContacts.isSupported
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _picking || _importing ? null : () => _pickMore(),
                      icon: const Icon(Icons.import_contacts_outlined),
                      label: Text(
                        _staged.isEmpty
                            ? 'Choose from phone book'
                            : 'Add another from phone book',
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _importing || _picking || _staged.isEmpty
                          ? null
                          : _importSelected,
                      child: Text(
                        _importing
                            ? 'Bringing them in…'
                            : _staged.isEmpty
                                ? 'Choose people to bring in'
                                : _staged.length == 1
                                    ? 'Bring 1 person in'
                                    : 'Bring ${_staged.length} people in',
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_booting || (_picking && _staged.isEmpty)) {
      return const Center(
        child: EmberLoader(
          size: 56,
          label: 'Opening your phone book…',
        ),
      );
    }

    if (!_deviceContacts.isSupported) {
      return _MessagePane(
        title: 'Phone book lives on your phone',
        body:
            'Import is ready on iPhone and Android. On those devices, Ember opens your phone book so you can choose who to keep close.',
        actionLabel: 'Back to people',
        onAction: () => context.pop(),
      );
    }

    if (_error != null && _staged.isEmpty) {
      return _MessagePane(
        title: 'Could not open your phone book',
        body: _error!,
        actionLabel: 'Try again',
        onAction: () => _pickMore(),
        secondaryLabel: 'Not now',
        onSecondary: () => context.pop(),
      );
    }

    if (_staged.isEmpty) {
      return _MessagePane(
        title: 'Choose who to keep close',
        body:
            'Ember opens your full phone book each time — not a leftover list. Pick people there, then bring them in.',
        actionLabel: 'Choose from phone book',
        onAction: () => _pickMore(),
        secondaryLabel: 'Not now',
        onSecondary: () => context.pop(),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            'Ready to bring in. Tap below anytime to open your phone book again and add more.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              _error!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: _staged.length,
            itemBuilder: (context, i) {
              final c = _staged[i];
              final subtitle = [
                if (c.phone != null && c.phone!.isNotEmpty) c.phone!,
                if (c.email != null && c.email!.isNotEmpty) c.email!,
              ].join(' · ');
              return ListTile(
                title: Text(c.name, style: theme.textTheme.titleSmall),
                subtitle: Text(
                  subtitle.isEmpty ? 'No phone on file' : subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                trailing: IconButton(
                  tooltip: 'Remove',
                  onPressed: _importing ? null : () => _removeStaged(c),
                  icon: const Icon(Icons.close),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MessagePane extends StatelessWidget {
  const _MessagePane({
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
    this.secondaryLabel,
    this.onSecondary,
  });

  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
      children: [
        Text(title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 12),
        Text(
          body,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: onAction, child: Text(actionLabel)),
        if (secondaryLabel != null && onSecondary != null) ...[
          const SizedBox(height: 8),
          TextButton(onPressed: onSecondary, child: Text(secondaryLabel!)),
        ],
      ],
    );
  }
}
