/// Visual glow on avatars. Gold means it is time to reach out — not that the
/// connection is warm. Calm contacts stay full-color with no ring.
enum GlowWarmth { warm, cooling, cold }

/// Map API warmth / Home bucket onto avatar glow.
///
/// - Gold glow ([GlowWarmth.warm]): due, overdue, or never contacted
/// - Soft glow ([GlowWarmth.cooling]): coming up soon
/// - No glow ([GlowWarmth.cold]): warm / ok / no cadence (not an action item)
GlowWarmth glowWarmthFor({
  required String warmth,
  String? homeBucket,
}) {
  if (warmth == 'archived') return GlowWarmth.cold;

  if (homeBucket == 'overdue' ||
      homeBucket == 'due' ||
      warmth == 'overdue' ||
      warmth == 'due' ||
      warmth == 'never') {
    return GlowWarmth.warm;
  }

  if (homeBucket == 'upcoming') return GlowWarmth.cooling;

  // Warm connections and people without a rhythm — calm, no action glow.
  if (warmth == 'warm' ||
      homeBucket == 'ok' ||
      warmth == 'no_cadence' ||
      homeBucket == null) {
    return GlowWarmth.cold;
  }

  return GlowWarmth.cold;
}
