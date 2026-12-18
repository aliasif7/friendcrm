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

/// Relative time until a hello is due, e.g. "in 3 days".
String timeUntilReachOut(Contact contact, {DateTime? now}) {
  final due = contact.nextDueAt;
  if (due == null) return '';
  final clock = now ?? DateTime.now();
  final diff = due.toLocal().difference(clock);
  if (diff.isNegative) return 'now';
  if (diff.inHours < 1) return 'soon';
  if (diff.inHours < 24) {
    final hours = diff.inHours;
    return hours == 1 ? 'in 1 hour' : 'in $hours hours';
  }
  final days = diff.inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'in 1 day';
  return 'in $days days';
}

String suggestedNudge(Contact contact, {DateTime? now}) {
  if (contact.archivedAt != null) return 'Resting in the archive';

  final bucket = contact.homeBucket;
  if (bucket == 'upcoming') {
    final left = timeUntilReachOut(contact, now: now);
    return left.isEmpty ? 'A hello soon would be lovely' : 'Hello $left';
  }
  if (bucket == 'overdue' || contact.warmth == 'never') {
    return "It's been a while with ${contact.name}";
  }
  if (bucket == 'due' || contact.warmth == 'due') {
    return 'A good moment to say hello';
  }
  if (contact.warmth == 'no_cadence' || contact.cadenceDays == null) {
    return 'No reminder set — reach out whenever it feels right';
  }
  if (bucket == 'ok' || contact.warmth == 'warm') {
    return 'Connection feels steady';
  }

  final glow = glowWarmthFor(warmth: contact.warmth, homeBucket: contact.homeBucket);
  switch (glow) {
    case GlowWarmth.warm:
      return 'A good moment to say hello';
    case GlowWarmth.cooling:
      return 'A hello soon would be lovely';
    case GlowWarmth.cold:
      return 'Connection feels steady';
  }
}

String warmthLabel(Contact contact) {
  final glow = glowWarmthFor(warmth: contact.warmth, homeBucket: contact.homeBucket);
  switch (glow) {
    case GlowWarmth.warm:
      return 'Reach out';
    case GlowWarmth.cooling:
      return 'Coming up';
    case GlowWarmth.cold:
      return 'Warm';
  }
}

/// Contact-page status, written as a full phrase instead of a bare chip.
String contactStatusLabel(Contact contact) {
  if (contact.archivedAt != null) return 'Resting in the archive';
  switch (warmthLabel(contact)) {
    case 'Reach out':
      return 'Time to say hello';
    case 'Coming up':
      return 'Hello coming up';
    case 'Warm':
      return 'In a good place';
    default:
      return warmthLabel(contact);
  }
}

String? _monthDayYear(DateTime? at) {
  if (at == null) return null;
  final local = at.toLocal();
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${months[local.month - 1]} ${local.day}, ${local.year}';
}

/// Calendar date of the last noted hello.
String lastHelloLabel(Contact contact) {
  return _monthDayYear(contact.lastContactedAt) ?? 'Not noted yet';
}

/// How you usually say hi — never raw API values like `text`.
String? preferredChannelLabel(String? channel) {
  switch (channel) {
    case 'text':
      return 'Text';
    case 'email':
      return 'Email';
    case 'call':
      return 'Call';
    case 'other':
      return 'Other';
    default:
      return null;
  }
}

/// Plain-language reminder rhythm from cadence days.
String? cadenceRhythmLabel(int? days) {
  if (days == null) return null;
  switch (days) {
    case 7:
      return 'Weekly';
    case 14:
      return 'Every 2 weeks';
    case 30:
      return 'Monthly';
    case 90:
      return 'Quarterly';
    default:
      return 'Every $days days';
  }
}

/// When the next hello nudge is due: date + relative when useful.
String? nextHelloLabel(Contact contact, {DateTime? now}) {
  final due = contact.nextDueAt;
  if (due == null) return null;
  final clock = now ?? DateTime.now();
  final relative = timeUntilReachOut(contact, now: clock);
  final local = due.toLocal();
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final date = '${months[local.month - 1]} ${local.day}';

  if (relative == 'now') return 'Now';
  if (relative == 'today') return 'Today';
  if (relative == 'soon') return 'Soon';
  if (relative.isEmpty) return date;
  return '$date · $relative';
}

String homeSectionTitle(String bucket) {
  switch (bucket) {
    case 'reach_out':
    case 'overdue':
    case 'due':
      return 'Who to message';
    case 'groups':
      return 'Groups to message';
    case 'upcoming':
      return 'Coming up';
    case 'warm':
    case 'ok':
      return 'Warm connections';
    default:
      return bucket;
  }
}
