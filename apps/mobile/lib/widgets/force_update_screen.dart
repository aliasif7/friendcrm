import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/force_update.dart';
import '../theme/ember_theme.dart';
import 'ember_mark.dart';

/// Full-screen, non-dismissible gate when a newer TestFlight / store build is required.
class ForceUpdateScreen extends StatelessWidget {
  const ForceUpdateScreen({super.key, required this.requirement});

  final ForceUpdateRequirement requirement;

  bool get _isIos => !kIsWeb && Platform.isIOS;

  Future<void> _openUpdate() async {
    final raw = requirement.updateUrl ?? (_isIos ? 'itms-beta://' : '');
    if (raw.isEmpty) return;
    final uri = Uri.tryParse(raw);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && _isIos) {
      await launchUrl(
        Uri.parse('itms-beta://'),
        mode: LaunchMode.externalApplication,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final min = requirement.minBuild;
    final current = requirement.currentBuild;
    final storeName = _isIos ? 'TestFlight' : 'the store';
    final cta = _isIos ? 'Update in TestFlight' : 'Update now';

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              const Spacer(flex: 2),
              const EmberMark(size: 88),
              const SizedBox(height: 28),
              Text(
                'Update Ember',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontFamily: EmberTheme.headingFamily,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                min > 0
                    ? 'Build $min is available. This install (build $current) can no longer be used.'
                    : 'A newer build is available. Please update to continue.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Open $storeName, update Ember, then return here.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const Spacer(flex: 3),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _openUpdate,
                  child: Text(cta),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
