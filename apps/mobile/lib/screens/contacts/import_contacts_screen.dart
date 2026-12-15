import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/device_contact_candidate.dart';
import '../../services/contact_import_matcher.dart';
import '../../services/device_contacts_service.dart';
import '../../state/contacts_state.dart';
import '../../theme/ember_theme.dart';
import '../../widgets/ember_loader.dart';

/// Pick people from the phone book and bring them into Ember.
class ImportContactsScreen extends StatefulWidget {
  const ImportContactsScreen({
    super.key,
    this.deviceContacts = const DeviceContactsService(),
  });

  final DeviceContactsService deviceContacts;

  @override
  State<ImportContactsScreen> createState() => _ImportContactsScreenState();
}

class _ImportContactsScreenState extends State<ImportContactsScreen> {
  final _search = TextEditingController();
  final _selected = <String>{};

  bool _booting = true;
  bool _importing = false;
  DeviceContactsPermission? _permission;
  List<ImportMatch> _matches = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startImport());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _startImport() async {
    setState(() {
      _booting = true;
      _error = null;
    });

    if (!widget.deviceContacts.isSupported) {
      setState(() {
        _permission = DeviceContactsPermission.unsupported;
        _booting = false;
      });
      return;
    }

    final permission = await widget.deviceContacts.requestPermission();
    if (!mounted) return;

    if (permission != DeviceContactsPermission.granted) {
      setState(() {
        _permission = permission;
        _booting = false;
      });
      return;
    }

    try {
      final contactsState = context.read<ContactsState>();
      await Future.wait([
        contactsState.refreshContacts(),
        contactsState.refreshContacts(status: 'archived'),
      ]);
      final device = await widget.deviceContacts.loadCandidates();
      if (!mounted) return;

      final index = ExistingContactIndex.fromContacts([
        ...contactsState.active,
        ...contactsState.archived,
      ]);
      final matches = matchDeviceContacts(device: device, index: index);

      setState(() {
        _permission = DeviceContactsPermission.granted;
        _matches = matches;
        _selected.clear();
        _booting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _permission = DeviceContactsPermission.granted;
        _error = 'Something got in the way of reading your phone book.';
        _booting = false;
      });
    }
  }

  List<ImportMatch> get _visible {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _matches;
    return _matches
        .where((m) => m.candidate.name.toLowerCase().contains(q))
        .toList();
  }

  int get _selectableCount =>
      _matches.where((m) => !m.alreadyInEmber).length;

  void _toggle(ImportMatch match) {
    if (match.alreadyInEmber || _importing) return;
    setState(() {
      if (_selected.contains(match.candidate.id)) {
        _selected.remove(match.candidate.id);
      } else {
        _selected.add(match.candidate.id);
      }
    });
  }

  void _selectAllVisible() {
    setState(() {
      for (final m in _visible) {
        if (!m.alreadyInEmber) _selected.add(m.candidate.id);
      }
    });
  }

  void _clearSelection() => setState(_selected.clear);

  Future<void> _importSelected() async {
    if (_selected.isEmpty || _importing) return;

    final toImport = _matches
        .where((m) => _selected.contains(m.candidate.id) && !m.alreadyInEmber)
        .map((m) => m.candidate)
        .toList();
    if (toImport.isEmpty) return;

    setState(() {
      _importing = true;
      _error = null;
    });

    try {
      final index = ExistingContactIndex.fromContacts([
        ...context.read<ContactsState>().active,
        ...context.read<ContactsState>().archived,
      ]);

      final bodies = <Map<String, dynamic>>[];
      for (final candidate in toImport) {
        if (index.alreadyExists(candidate)) continue;
        bodies.add(emberBodyFromDeviceContact(candidate));
        index.rememberImported(
          name: candidate.name,
          phone: candidate.phone,
          email: candidate.email,
        );
      }

      final contactsState = context.read<ContactsState>();
      final created = <String>[];
      var failures = 0;
      for (final body in bodies) {
        try {
          final contact =
              await contactsState.createContact(body, refreshLists: false);
          created.add(contact.name);
        } catch (_) {
          failures++;
        }
      }
      if (created.isNotEmpty) {
        await Future.wait([
          contactsState.refreshHome(),
          contactsState.refreshContacts(),
        ]);
      }
      if (!mounted) return;

      if (created.isEmpty) {
        setState(() {
          _error =
              'Could not bring those people in just now. Try again in a moment.';
          _importing = false;
        });
        return;
      }

      final label = failures > 0
          ? (created.length == 1
              ? 'Brought ${created.first} in; a few could not be added'
              : 'Brought ${created.length} people in; a few could not be added')
          : (created.length == 1
              ? 'Brought ${created.first} into Ember'
              : 'Brought ${created.length} people into Ember');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
      if (context.canPop()) {
        context.pop(created.length);
      } else {
        context.go('/contacts');
      }
    } catch (e) {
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
      appBar: AppBar(
        title: const Text('From your phone'),
        actions: [
          if (_permission == DeviceContactsPermission.granted &&
              !_booting &&
              _selectableCount > 0)
            TextButton(
              onPressed: _importing
                  ? null
                  : (_selected.length >= _selectableCount
                      ? _clearSelection
                      : _selectAllVisible),
              child: Text(
                _selected.length >= _selectableCount ? 'Clear' : 'Select all',
              ),
            ),
        ],
      ),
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
      bottomNavigationBar: _permission == DeviceContactsPermission.granted &&
              !_booting &&
              _selectableCount > 0
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton(
                  onPressed:
                      _importing || _selected.isEmpty ? null : _importSelected,
                  child: Text(
                    _importing
                        ? 'Bringing them in…'
                        : _selected.isEmpty
                            ? 'Choose people to bring in'
                            : _selected.length == 1
                                ? 'Bring 1 person in'
                                : 'Bring ${_selected.length} people in',
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_booting) {
      return const Center(
        child: EmberLoader(
          size: 56,
          label: 'Looking through your phone book…',
        ),
      );
    }

    if (_permission == DeviceContactsPermission.unsupported) {
      return _MessagePane(
        title: 'Phone book lives on your phone',
        body:
            'Import is ready on iPhone and Android. On those devices, Ember will ask for Contacts only when you start bringing people in.',
        actionLabel: 'Back to people',
        onAction: () => context.pop(),
      );
    }

    if (_permission == DeviceContactsPermission.denied) {
      return _MessagePane(
        title: 'Ember needs a quiet look at your phone book',
        body:
            'Nothing was added. You can turn on Contacts for Ember in your phone Settings, then come back here when you are ready.',
        actionLabel: 'Try again',
        onAction: _startImport,
        secondaryLabel: 'Not now',
        onSecondary: () => context.pop(),
      );
    }

    if (_error != null && _matches.isEmpty) {
      return _MessagePane(
        title: 'Could not read your phone book',
        body: _error!,
        actionLabel: 'Try again',
        onAction: _startImport,
      );
    }

    if (_matches.isEmpty) {
      return _MessagePane(
        title: 'Your phone book looks quiet',
        body:
            'Ember did not find named people to bring in. You can still add someone by hand.',
        actionLabel: 'Add someone',
        onAction: () => context.push('/contacts/new'),
      );
    }

    final visible = _visible;
    final alreadyCount = _matches.where((m) => m.alreadyInEmber).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            alreadyCount > 0
                ? 'Choose who to keep close. People already in Ember stay marked so you do not double up.'
                : 'Choose who to keep close. Ember only adds the people you pick.',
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _search,
            enabled: !_importing,
            decoration: InputDecoration(
              hintText: 'Search your phone book',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                    ),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    'No names match that search',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final match = visible[i];
                    return _DeviceContactTile(
                      match: match,
                      selected: _selected.contains(match.candidate.id),
                      enabled: !_importing,
                      onToggle: () => _toggle(match),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _DeviceContactTile extends StatelessWidget {
  const _DeviceContactTile({
    required this.match,
    required this.selected,
    required this.enabled,
    required this.onToggle,
  });

  final ImportMatch match;
  final bool selected;
  final bool enabled;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = match.candidate;
    final subtitle = _subtitle(c);
    final already = match.alreadyInEmber;

    return ListTile(
      onTap: already || !enabled ? null : onToggle,
      leading: Checkbox(
        value: already ? true : selected,
        onChanged: already || !enabled ? null : (_) => onToggle(),
      ),
      title: Text(
        c.name,
        style: theme.textTheme.titleSmall?.copyWith(
          color: already
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        already
            ? (subtitle == null
                ? 'Already in Ember'
                : '$subtitle · Already in Ember')
            : (subtitle ?? 'No phone or email on file'),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  String? _subtitle(DeviceContactCandidate c) {
    final parts = <String>[];
    if (c.phone != null && c.phone!.isNotEmpty) parts.add(c.phone!);
    if (c.email != null && c.email!.isNotEmpty) parts.add(c.email!);
    if (parts.isEmpty) return null;
    return parts.join(' · ');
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
