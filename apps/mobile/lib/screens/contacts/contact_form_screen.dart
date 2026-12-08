import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/cadence.dart';
import '../../models/contact.dart';
import '../../services/api_client.dart';
import '../../state/contacts_state.dart';

class ContactFormScreen extends StatefulWidget {
  const ContactFormScreen({super.key, this.contactId});

  final String? contactId;

  @override
  State<ContactFormScreen> createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends State<ContactFormScreen> {
  final _name = TextEditingController();
  final _how = TextEditingController();
  final _notes = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _customDays = TextEditingController();

  String? _channel;
  String _cadencePreset = 'monthly';
  DateTime? _lastContactedAt;
  bool _loading = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.contactId != null) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final c = await context.read<ContactsState>().getContact(widget.contactId!);
      _name.text = c.name;
      _how.text = c.howYouKnowThem ?? '';
      _notes.text = c.notes ?? '';
      _email.text = c.email ?? '';
      _phone.text = c.phone ?? '';
      _channel = c.preferredChannel;
      _lastContactedAt = c.lastContactedAt;
      _cadencePreset = cadencePresetForDays(c.cadenceDays);
      if (_cadencePreset == 'custom' && c.cadenceDays != null) {
        _customDays.text = '${c.cadenceDays}';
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
    _how.dispose();
    _notes.dispose();
    _email.dispose();
    _phone.dispose();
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

  Future<void> _pickLastContacted() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _lastContactedAt?.toLocal() ?? now,
      firstDate: DateTime(now.year - 20),
      lastDate: now,
    );
    if (picked == null) return;
    setState(() {
      _lastContactedAt = DateTime.utc(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{
        'name': _name.text.trim(),
        'howYouKnowThem': _how.text.trim().isEmpty ? null : _how.text.trim(),
        'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'preferredChannel': _channel,
        'cadenceDays': _resolveCadence(),
        'lastContactedAt': _lastContactedAt?.toUtc().toIso8601String(),
      };
      final state = context.read<ContactsState>();
      final Contact contact;
      if (widget.contactId == null) {
        contact = await state.createContact(body);
      } else {
        contact = await state.updateContact(widget.contactId!, body);
      }
      if (!mounted) return;
      // Prefer pop so the parent detail route can apply the returned Contact
      // (nested edit keeps DetailState mounted — go() alone leaves stale chips).
      if (context.canPop()) {
        context.pop(contact);
      } else {
        context.go('/contacts/${contact.id}');
      }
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
    final isEdit = widget.contactId != null;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit contact' : 'New contact')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Name *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _how,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'How you know them',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notes,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Notes',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  // ignore: deprecated_member_use
                  value: _channel,
                  decoration: const InputDecoration(
                    labelText: 'Preferred channel',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('None')),
                    DropdownMenuItem(value: 'text', child: Text('Text')),
                    DropdownMenuItem(value: 'email', child: Text('Email')),
                    DropdownMenuItem(value: 'call', child: Text('Call')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (v) => setState(() => _channel = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: _cadencePreset,
                  decoration: const InputDecoration(
                    labelText: 'Cadence',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'none', child: Text('No reminders')),
                    DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                    DropdownMenuItem(value: 'biweekly', child: Text('Biweekly')),
                    DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                    DropdownMenuItem(value: 'quarterly', child: Text('Quarterly')),
                    DropdownMenuItem(value: 'custom', child: Text('Custom days')),
                  ],
                  onChanged: (v) => setState(() => _cadencePreset = v ?? 'monthly'),
                ),
                if (_cadencePreset == 'custom') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _customDays,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Days between reach-outs',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Last contacted'),
                  subtitle: Text(
                    _lastContactedAt == null
                        ? 'Never (due immediately if cadence is set)'
                        : DateFormat.yMMMd().format(_lastContactedAt!.toLocal()),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_lastContactedAt != null)
                        IconButton(
                          tooltip: 'Clear',
                          onPressed: () => setState(() => _lastContactedAt = null),
                          icon: const Icon(Icons.clear),
                        ),
                      TextButton(
                        onPressed: _pickLastContacted,
                        child: const Text('Set date'),
                      ),
                    ],
                  ),
                ),
                if (_cadencePreset != 'none' && _lastContactedAt == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'Contacts with a cadence and no last-contacted date are due immediately until you log a reach-out.',
                    ),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save'),
                ),
              ],
            ),
    );
  }
}
