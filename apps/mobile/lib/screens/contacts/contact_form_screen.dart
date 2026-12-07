import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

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
  bool _loading = false;
  bool _saving = false;
  String? _error;
  Contact? _existing;

  static const _presets = <String, int?>{
    'none': null,
    'weekly': 7,
    'biweekly': 14,
    'monthly': 30,
    'quarterly': 90,
    'custom': -1,
  };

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
      _existing = c;
      _name.text = c.name;
      _how.text = c.howYouKnowThem ?? '';
      _notes.text = c.notes ?? '';
      _email.text = c.email ?? '';
      _phone.text = c.phone ?? '';
      _channel = c.preferredChannel;
      if (c.cadenceDays == null) {
        _cadencePreset = 'none';
      } else if (c.cadenceDays == 7) {
        _cadencePreset = 'weekly';
      } else if (c.cadenceDays == 14) {
        _cadencePreset = 'biweekly';
      } else if (c.cadenceDays == 30) {
        _cadencePreset = 'monthly';
      } else if (c.cadenceDays == 90) {
        _cadencePreset = 'quarterly';
      } else {
        _cadencePreset = 'custom';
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
    final v = _presets[_cadencePreset];
    if (v == null) return null;
    if (v == -1) {
      final n = int.tryParse(_customDays.text.trim());
      if (n == null || n < 1 || n > 365) {
        throw ApiException(422, 'validation_error', 'Custom cadence must be 1–365 days');
      }
      return n;
    }
    return v;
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
      };
      final state = context.read<ContactsState>();
      final Contact contact;
      if (widget.contactId == null) {
        contact = await state.createContact(body);
      } else {
        contact = await state.updateContact(widget.contactId!, body);
      }
      if (!mounted) return;
      // Replace stack so Home/Contacts tabs don't keep a stale form route.
      context.go('/contacts/${contact.id}');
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
                if (_existing?.lastContactedAt == null && !isEdit)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'New contacts with a cadence are due immediately until you log a reach-out.',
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
