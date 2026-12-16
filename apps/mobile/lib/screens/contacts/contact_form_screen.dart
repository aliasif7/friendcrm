import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/cadence.dart';
import '../../models/contact.dart';
import '../../services/api_client.dart';
import '../../services/contact_import_matcher.dart';
import '../../services/contact_photo_picker.dart';
import '../../state/contacts_state.dart';
import '../../theme/warmth.dart';
import '../../widgets/ember_loader.dart';
import '../../widgets/glow_avatar.dart';
import '../../widgets/same_person_dialog.dart';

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
  final _linkedin = TextEditingController();
  final _instagram = TextEditingController();
  final _customDays = TextEditingController();

  String? _channel;
  String _cadencePreset = 'monthly';
  DateTime? _lastContactedAt;
  String? _photoData;
  bool _photoCleared = false;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  final _photoPicker = ContactPhotoPicker();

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
      _linkedin.text = c.linkedinUrl ?? '';
      _instagram.text = c.instagramHandle ?? '';
      _channel = c.preferredChannel;
      _lastContactedAt = c.lastContactedAt;
      _photoData = c.photoData;
      _photoCleared = false;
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
    _linkedin.dispose();
    _instagram.dispose();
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

  Future<void> _pickPhoto() async {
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
            if (_photoData != null)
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
    if (action == 'remove') {
      setState(() {
        _photoData = null;
        _photoCleared = true;
      });
      return;
    }
    try {
      final source =
          action == 'camera' ? ImageSource.camera : ImageSource.gallery;
      final encoded = await _photoPicker.pick(source: source, context: context);
      if (encoded == null || !mounted) return;
      setState(() {
        _photoData = encoded;
        _photoCleared = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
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

  Future<ExistingContactIndex> _loadDuplicateIndex() async {
    final state = context.read<ContactsState>();
    await Future.wait([
      state.refreshContacts(),
      state.refreshContacts(status: 'archived'),
    ]);
    return ExistingContactIndex.fromContacts([
      ...state.active,
      ...state.archived,
    ]);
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
        'linkedinUrl': _linkedin.text.trim().isEmpty ? null : _linkedin.text.trim(),
        'instagramHandle': _instagram.text.trim().isEmpty
            ? null
            : _instagram.text.trim().replaceFirst(RegExp(r'^@'), ''),
        'preferredChannel': _channel,
        'cadenceDays': _resolveCadence(),
        'lastContactedAt': _lastContactedAt?.toUtc().toIso8601String(),
      };
      if (_photoData != null) {
        body['photoData'] = _photoData;
      } else if (_photoCleared && widget.contactId != null) {
        body['photoData'] = null;
      }
      final state = context.read<ContactsState>();

      final index = await _loadDuplicateIndex();
      if (!mounted) return;
      final match = index.findDetailMatch(
        phone: body['phone'] as String?,
        email: body['email'] as String?,
        excludeId: widget.contactId,
      );

      var createAsNew = widget.contactId == null;
      Contact? mergeTarget;
      if (match != null) {
        final choice = await showSamePersonConfirmDialog(
          context: context,
          incomingName: body['name'] as String,
          match: match,
        );
        if (!mounted) return;
        if (choice == null) {
          setState(() => _saving = false);
          return;
        }
        if (choice == SamePersonChoice.samePerson) {
          createAsNew = false;
          mergeTarget = match.contact;
        }
      }

      final Contact contact;
      if (mergeTarget != null) {
        final patch = mergeIncomingIntoExisting(mergeTarget, body);
        // Keep cadence / last-talked from the form when merging a new entry in.
        if (widget.contactId == null) {
          if (body['cadenceDays'] != null && mergeTarget.cadenceDays == null) {
            patch['cadenceDays'] = body['cadenceDays'];
          }
          if (body['lastContactedAt'] != null &&
              mergeTarget.lastContactedAt == null) {
            patch['lastContactedAt'] = body['lastContactedAt'];
          }
          if (body['preferredChannel'] != null &&
              mergeTarget.preferredChannel == null) {
            patch['preferredChannel'] = body['preferredChannel'];
          }
        }
        contact = patch.isEmpty
            ? mergeTarget
            : await state.updateContact(mergeTarget.id, patch);
      } else if (createAsNew) {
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
      appBar: AppBar(title: Text(isEdit ? 'Edit details' : 'Add someone')),
      body: _loading
          ? const Center(child: EmberLoader(size: 56))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: GestureDetector(
                    onTap: _pickPhoto,
                    child: GlowAvatar(
                      name: _name.text.trim().isEmpty ? 'Someone' : _name.text,
                      warmth: GlowWarmth.cold,
                      photoData: _photoData,
                      size: 72,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton(
                    onPressed: _pickPhoto,
                    child: Text(_photoData == null ? 'Add a photo' : 'Change photo'),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Name *',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _how,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'How you know them',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notes,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Notes',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _linkedin,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'LinkedIn profile URL',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _instagram,
                  decoration: const InputDecoration(
                    labelText: 'Instagram handle',
                    prefixText: '@',
                    hintText: 'For matching Instagram shares',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  // ignore: deprecated_member_use
                  value: _channel,
                  decoration: const InputDecoration(
                    labelText: 'Preferred way to reach them',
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
                    labelText: 'Reminder rhythm',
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
                      labelText: 'Days between hellos',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Last talked'),
                  subtitle: Text(
                    _lastContactedAt == null
                        ? 'Not noted yet — they will show up as someone to say hello to'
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
                      'If a reminder is set and last talked is empty, they will appear as someone to say hello to.',
                    ),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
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
