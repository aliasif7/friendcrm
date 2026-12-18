// Cadence presets shared with the API contract (builder brief §7).
// Values must stay in sync with CADENCE_PRESETS in services/api/src/lib/cadence.ts.
// Custom = any int 1–365.

const Map<String, int> kCadencePresets = {
  'weekly': 7,
  'biweekly': 14,
  'monthly': 30,
  'quarterly': 90,
  'semiannual': 180,
};

/// New people start on a six-month hello rhythm.
const String kDefaultContactCadencePreset = 'semiannual';
const int kDefaultContactCadenceDays = 180;

/// Warmth values returned by the API (PRD §7.4). Not a Home section label.
const Set<String> kWarmthStatuses = {
  'no_cadence',
  'never',
  'due',
  'overdue',
  'warm',
  'archived',
};

/// Home bucket values from `GET /v1/home` / contact.homeBucket.
const Set<String> kHomeBuckets = {
  'overdue',
  'due',
  'upcoming',
  'ok',
};

String cadencePresetForDays(int? days) {
  if (days == null) return 'none';
  for (final entry in kCadencePresets.entries) {
    if (entry.value == days) return entry.key;
  }
  return 'custom';
}

int? cadenceDaysForPreset(String preset, {int? customDays}) {
  if (preset == 'none') return null;
  if (preset == 'custom') return customDays;
  return kCadencePresets[preset];
}

/// Resolves a form preset + optional custom-days field to `cadenceDays`.
/// Throws [FormatException] when custom days are missing or out of 1–365.
int? resolveCadenceDays(String preset, String customDaysText) {
  if (preset == 'custom') {
    final n = int.tryParse(customDaysText.trim());
    if (n == null || n < 1 || n > 365) {
      throw const FormatException('Custom cadence must be 1–365 days');
    }
    return n;
  }
  return cadenceDaysForPreset(preset);
}
