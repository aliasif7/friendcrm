// Cadence presets shared with the API contract (builder brief §7).
// Values must stay in sync with CADENCE_PRESETS in services/api/src/lib/cadence.ts.
// Custom = any int 1–365.

const Map<String, int> kCadencePresets = {
  'weekly': 7,
  'biweekly': 14,
  'monthly': 30,
  'quarterly': 90,
};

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
