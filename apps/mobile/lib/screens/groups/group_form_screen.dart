import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/cadence.dart';
import '../../models/contact.dart';
import '../../models/contact_group.dart';
import '../../services/api_client.dart';
import '../../state/contacts_state.dart';
import '../../state/groups_state.dart';
import '../../widgets/ember_loader.dart';
import '../../widgets/glow_avatar.dart';
import '../../theme/warmth.dart';

class GroupFormScreen extends StatefulWidget {
  const GroupFormScreen({super.key, this.groupId});

  final String? groupId;

  @override
  State<GroupFormScreen> createState() => _GroupFormScreenState();
}

class _GroupFormScreenState extends State<GroupFormScreen> {
  final _name = TextEditingController();
  final _notes = TextEditingController();
  final _customDays = TextEditingController();

  String _cadencePreset = 'monthly';
  final Set<String> _selectedIds = {};
  bool _loading = false;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.groupId != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    setState(() => _loading = true);
    try {
      final contacts = context.read<ContactsState>();
      if (contacts.active.isEmpty) {
        await contacts.refreshContacts();
      }
      if (_isEdit) {
        final group = await context.read<GroupsState>().getGroup(widget.groupId!);
        _name.text = group.name;
        _notes.text = group.notes ?? '';
        _cadencePreset = cadencePresetForDays(group.cadenceDays);
        if (_cadencePreset == 'custom' && group.cadenceDays != null) {
          _customDays.text = '${group.cadenceDays}';
        }
        _selectedIds
          ..clear()
          ..addAll(group.members.map((m) => m.contactId));
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _customDays.dispose();
    super.dispose();
  }

  int? _resolveCadence() {
    if (_cadencePreset == 'custom') {
      final n = int.tryParse(_customDays.text.trim());
      if (n == null || n < 1 || n > 365) {
        throw ApiException(422, 'validation_error', 'Custom cadence must be 1–365 days');
      }
      return n;
    }
    return cadenceDaysForPreset(_cadencePreset);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give this group a name');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{
        'name': name,
        'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        'cadenceDays': _resolveCadence(),
        'contactIds': _selectedIds.toList(),
      };
      final groups = context.read<GroupsState>();
      final ContactGroup saved;
      if (_isEdit) {
        saved = await groups.updateGroup(widget.groupId!, body);
      } else {
        saved = await groups.createGroup(body);
      }
      await context.read<ContactsState>().refreshHome();
      if (!mounted) return;
      context.pop(saved);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contacts = context.watch<ContactsState>().active;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit group' : 'New group'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: EmberLoader(size: 56))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
              children: [
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Group name',
                    hintText: 'College friends, work mentors…',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _notes,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    hintText: 'Why this circle matters',
                  ),
                ),
                const SizedBox(height: 20),
                Text('Remind me to message', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: _cadencePreset,
                  items: const [
                    DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                    DropdownMenuItem(value: 'biweekly', child: Text('Every two weeks')),
                    DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                    DropdownMenuItem(value: 'quarterly', child: Text('Quarterly')),
                    DropdownMenuItem(value: 'custom', child: Text('Custom days')),
                    DropdownMenuItem(value: 'none', child: Text('No reminder')),
                  ],
                  onChanged: (v) => setState(() => _cadencePreset = v ?? 'monthly'),
                ),
                if (_cadencePreset == 'custom') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _customDays,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Days between messages',
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                Text('People in this group', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  'Pick who belongs here. You can change this later.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                if (contacts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Add people first, then put them in a group.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  ...contacts.map((Contact c) {
                    final selected = _selectedIds.contains(c.id);
                    return CheckboxListTile(
                      value: selected,
                      contentPadding: EdgeInsets.zero,
                      secondary: GlowAvatar(
                        name: c.name,
                        warmth: glowWarmthFor(
                          warmth: c.warmth,
                          homeBucket: c.homeBucket,
                        ),
                        photoData: c.photoData,
                        size: 40,
                      ),
                      title: Text(c.name),
                      subtitle: c.howYouKnowThem == null || c.howYouKnowThem!.isEmpty
                          ? null
                          : Text(
                              c.howYouKnowThem!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      onChanged: (v) {
                        setState(() {
                          if (v == true) {
                            _selectedIds.add(c.id);
                          } else {
                            _selectedIds.remove(c.id);
                          }
                        });
                      },
                    );
                  }),
              ],
            ),
    );
  }
}
