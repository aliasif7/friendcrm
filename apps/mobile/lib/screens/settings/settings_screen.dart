import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../config/api_config.dart';
import '../../services/push_service.dart';
import '../../state/auth_state.dart';
import '../../temporary/test_reminder_control.dart';
import '../../theme/theme_controller.dart';
import '../../widgets/ember_mark.dart';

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

  Future<void> _setGentleReminders(bool enabled) async {
    final push = context.read<PushService>();
    if (enabled) {
      final ok = await push.requestPermissionAndRegister();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Gentle reminders are on'
                : (push.lastError ??
                    'Reminders are not available yet. Check notification permission, then try again.'),
          ),
        ),
      );
      setState(() {});
      return;
    }

    final ok = await push.unregister();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Gentle reminders are off'
              : (push.lastError ??
                  'Could not turn off gentle reminders. Try again.'),
        ),
      ),
    );
    setState(() {});
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete your Ember account?'),
        content: const Text(
          'This immediately deletes your account, people, and history. This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep account')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Delete account',
              style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant),
            ),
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
    final theme = context.watch<ThemeController>();
    final user = auth.user;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Center(child: EmberMark(size: 64)),
          const SizedBox(height: 12),
          Center(
            child: Text('Ember', style: Theme.of(context).textTheme.titleLarge),
          ),
          const SizedBox(height: 8),
          Text(
            user?.email ?? '',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'API · ${ApiConfig.appEnv} · ${ApiConfig.apiBaseUrl}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          Text('Why Ember?', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            'An ember is that little glow left after a fire dies down. '
            'Friendships are kind of the same. You do not need a big gesture, '
            'just a check-in every so often. Ember keeps a quiet list of the '
            'people you want to stay close with, and nudges you when it might '
            'be time to say hi.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Light appearance'),
            subtitle: const Text('Dark is the usual evening look. Light is optional.'),
            value: theme.isLight,
            onChanged: (v) => theme.setLight(v),
          ),
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Daily reminder'),
            subtitle: Text(
              user?.dailyReminderEnabled == true
                  ? 'Messages you once a day when at least one person needs a reach-out, at the time below'
                  : 'Off. When on, messages you once a day if someone needs a reach-out',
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
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Gentle reminders'),
            subtitle: const Text(
              'Warmth and due reach-out nudges via push',
            ),
            value: push.permissionGranted && push.lastToken != null,
            onChanged: _setGentleReminders,
          ),
          // TEMPORARY: remove TestReminderControl when push testing is done.
          const TestReminderControl(),
          const Divider(height: 32),
          Theme(
            data: Theme.of(context).copyWith(
              listTileTheme: Theme.of(context).listTileTheme.copyWith(
                    textColor: Theme.of(context).colorScheme.onSurfaceVariant,
                    iconColor: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: Text(
                'Timezone',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              subtitle: Text(
                _timezone.text,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              children: [
                Text(
                  'Set once for reminder timing. Most people never need to change this.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: _commonZones.contains(_timezone.text) ? _timezone.text : 'UTC',
                  decoration: const InputDecoration(
                    labelText: 'Timezone',
                    isDense: true,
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
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _saving ? null : _saveTimezone,
                    child: Text(_saving ? 'Saving…' : 'Save timezone'),
                  ),
                ),
              ],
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
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
