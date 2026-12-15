import '../models/contact.dart';
import 'warmth.dart';

/// Warm, human lines. Never guilt-inducing.
String lastTalkedNote(Contact contact, {DateTime? now}) {
  final at = contact.lastContactedAt;
  if (at == null) return 'No conversation noted yet';
  final clock = now ?? DateTime.now();
  final days = clock.difference(at.toLocal()).inDays;
  if (days <= 0) return 'You talked today';
  if (days == 1) return 'You talked yesterday';
  if (days < 21) return 'You talked $days days ago';
  final local = at.toLocal();
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return 'Last talked ${months[local.month - 1]} ${local.day}';
}

String suggestedNudge(Contact contact) {
  if (contact.archivedAt != null) return 'Resting in the archive';
  final glow = glowWarmthFor(warmth: contact.warmth, homeBucket: contact.homeBucket);
  switch (glow) {
    case GlowWarmth.cold:
      return "It's been a while with ${contact.name}";
    case GlowWarmth.cooling:
      if (contact.homeBucket == 'upcoming') {
        return 'A hello soon would be lovely';
      }
      if (contact.warmth == 'no_cadence') {
        return 'No reminder set — reach out whenever it feels right';
      }
      return 'A good moment to say hello';
    case GlowWarmth.warm:
      return 'Still glowing';
  }
}

String warmthLabel(Contact contact) {
  final glow = glowWarmthFor(warmth: contact.warmth, homeBucket: contact.homeBucket);
  switch (glow) {
    case GlowWarmth.warm:
      return 'Warm';
    case GlowWarmth.cooling:
      return 'Cooling';
    case GlowWarmth.cold:
      return 'Quiet';
  }
}

String homeSectionTitle(String bucket) {
  switch (bucket) {
    case 'overdue':
      return "It's been a while";
    case 'due':
      return 'A good time to reach out';
    case 'upcoming':
      return 'Coming up';
    default:
      return bucket;
  }
}
