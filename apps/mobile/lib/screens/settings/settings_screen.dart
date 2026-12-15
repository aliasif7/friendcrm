import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../config/api_config.dart';
import '../../services/push_service.dart';
import '../../state/auth_state.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _timezone = TextEditingController();
  bool _saving = false;
  bool _savingReminder = false;

  static const _commonZones = [
    'America/New_York',
    'America/Chicago',
    'America/Denver',
    'America/Los_Angeles',
    'America/Toronto',
    'Europe/London',
    'Europe/Paris',
    'Asia/Tokyo',
    'Australia/Sydney',
    'UTC',
  ];

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthState>().user;
    _timezone.text = user?.timezone ?? 'UTC';
  }

  @override
  void dispose() {
    _timezone.dispose();
    super.dispose();
  }

  Future<void> _saveTimezone() async {
    setState(() => _saving = true);
    try {
      await context.read<AuthState>().updateMe(timezone: _timezone.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Timezone saved')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static TimeOfDay _parseTime(String value) {
    final parts = value.split(':');
    final hour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 9 : 9;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
  }

  static String _formatTime(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  Future<void> _saveReminder({bool? enabled, String? time}) async {
    setState(() => _savingReminder = true);
    try {
      await context.read<AuthState>().updateMe(
            dailyReminderEnabled: enabled,
            dailyReminderTime: time,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enabled == false
                  ? 'Daily reminder turned off'
                  : 'Daily reminder saved',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _savingReminder = false);
    }
  }

  Future<void> _pickReminderTime(String current) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseTime(current),
      helpText: 'Daily reminder time',
    );
    if (picked == null || !mounted) return;
    await _saveReminder(time: _formatTime(picked));
  }

  Future<void> _enablePush() async {
    final push = context.read<PushService>();
    final ok = await push.requestPermissionAndRegister();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Notifications enabled'
              : 'Push not available yet (Firebase config missing or permission denied). Device registration is ready once FCM is configured.',
        ),
      ),
    );
    setState(() {});
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This immediately deletes your account, contacts, and history. This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<AuthState>().deleteAccount();
    if (!mounted) return;
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final push = context.watch<PushService>();
    final user = auth.user;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(user?.email ?? '', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            'API · ${ApiConfig.appEnv} · ${ApiConfig.apiBaseUrl}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            // ignore: deprecated_member_use
            value: _commonZones.contains(_timezone.text) ? _timezone.text : 'UTC',
            decoration: const InputDecoration(
              labelText: 'Timezone',
              border: OutlineInputBorder(),
            ),
            items: _commonZones
                .map((z) => DropdownMenuItem(value: z, child: Text(z)))
                .toList(),
            onChanged: (v) {
              if (v != null) {
                setState(() => _timezone.text = v);
              }
            },
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _saving ? null : _saveTimezone,
            child: Text(_saving ? 'Saving…' : 'Save timezone'),
          ),
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Daily reminder'),
            subtitle: Text(
              user?.dailyReminderEnabled == true
                  ? 'One reminder a day at the time below, in your timezone'
                  : 'Off. Turn on for one reminder each day',
            ),
            value: user?.dailyReminderEnabled ?? false,
            onChanged: _savingReminder
                ? null
                : (value) => _saveReminder(enabled: value),
          ),
          if (user?.dailyReminderEnabled == true)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Reminder time'),
              subtitle: Text(
                _parseTime(user?.dailyReminderTime ?? '09:00').format(context),
              ),
              trailing: const Icon(Icons.schedule),
              onTap: _savingReminder
                  ? null
                  : () => _pickReminderTime(user?.dailyReminderTime ?? '09:00'),
            ),
          const Divider(height: 32),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Push notifications'),
            subtitle: Text(
              push.permissionGranted
                  ? 'Permission granted${push.lastToken != null ? ' · token registered' : ''}'
                  : push.permissionAsked
                      ? 'Permission denied or Firebase not configured'
                      : 'Not requested yet',
            ),
            trailing: TextButton(
              onPressed: _enablePush,
              child: const Text('Enable'),
            ),
          ),
          const Divider(height: 32),
          OutlinedButton(
            onPressed: () async {
              await auth.logout();
              if (context.mounted) context.go('/');
            },
            child: const Text('Sign out'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _deleteAccount,
            child: Text(
              'Delete account',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }
}
