/// Visual warmth for glow rings, derived from recency of connection.
enum GlowWarmth { warm, cooling, cold }

/// Map API warmth and Home bucket onto the Ember glow system.
GlowWarmth glowWarmthFor({
  required String warmth,
  String? homeBucket,
}) {
  if (warmth == 'archived') return GlowWarmth.cold;
  if (homeBucket == 'overdue' || warmth == 'overdue' || warmth == 'never') {
    return GlowWarmth.cold;
  }
  if (homeBucket == 'due' || warmth == 'due') return GlowWarmth.cooling;
  if (homeBucket == 'upcoming') return GlowWarmth.cooling;
  if (warmth == 'warm' || homeBucket == 'ok') return GlowWarmth.warm;
  if (warmth == 'no_cadence') return GlowWarmth.cooling;
  return GlowWarmth.cooling;
}
