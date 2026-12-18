import 'package:flutter/material.dart';

import '../models/cadence.dart';
import '../services/api_client.dart';

/// Shared reminder-rhythm dropdown + optional custom-days field.
class CadencePickerField extends StatelessWidget {
  const CadencePickerField({
    super.key,
    required this.preset,
    required this.onPresetChanged,
    required this.customDaysController,
    this.label = 'Reminder rhythm',
    this.customDaysLabel = 'Days between check-ins',
  });

  final String preset;
  final ValueChanged<String> onPresetChanged;
  final TextEditingController customDaysController;
  final String label;
  final String customDaysLabel;

  /// Resolves [preset] + custom days text for API `cadenceDays`.
  static int? resolve(String preset, String customDaysText) {
    try {
      return resolveCadenceDays(preset, customDaysText);
    } on FormatException catch (e) {
      throw ApiException(422, 'validation_error', e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          // ignore: deprecated_member_use
          value: preset,
          decoration: InputDecoration(labelText: label),
          items: const [
            DropdownMenuItem(value: 'none', child: Text('No reminders')),
            DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
            DropdownMenuItem(value: 'biweekly', child: Text('Every two weeks')),
            DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
            DropdownMenuItem(value: 'quarterly', child: Text('Quarterly')),
            DropdownMenuItem(value: 'semiannual', child: Text('Every 6 months')),
            DropdownMenuItem(value: 'custom', child: Text('Custom days')),
          ],
          onChanged: (v) => onPresetChanged(v ?? kDefaultContactCadencePreset),
        ),
        if (preset == 'custom') ...[
          const SizedBox(height: 12),
          TextField(
            controller: customDaysController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: customDaysLabel),
          ),
        ],
      ],
    );
  }
}
