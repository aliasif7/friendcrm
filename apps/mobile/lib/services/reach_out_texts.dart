import '../models/contact.dart';

/// One suggested SMS body for the Home reach-out flow.
class ReachOutTextOption {
  const ReachOutTextOption({
    required this.id,
    required this.label,
    required this.body,
  });

  final String id;
  final String label;
  final String body;
}

/// First name-ish token for casual SMS greetings.
String firstNameOf(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return 'there';
  final token = trimmed.split(RegExp(r'\s+')).first;
  return token.isEmpty ? 'there' : token;
}

/// Builds two or three short, warm SMS options for [contact].
///
/// These are fallbacks when AI drafts are unavailable. They stay generic so a
/// saved label such as "From your phone" is never pasted into the text.
/// Keeps copy casual. No corporate tone, no em dashes.
List<ReachOutTextOption> buildReachOutTexts(
  Contact contact, {
  DateTime? now,
}) {
  final first = firstNameOf(contact.name);
  final clock = now ?? DateTime.now();
  final last = contact.lastContactedAt?.toLocal();
  final daysSince = last == null ? null : clock.difference(last).inDays;
  final overdue = contact.homeBucket == 'overdue' ||
      contact.warmth == 'overdue' ||
      contact.warmth == 'never';

  final options = <ReachOutTextOption>[];

  if (last == null || contact.warmth == 'never') {
    options.add(
      ReachOutTextOption(
        id: 'reconnect',
        label: 'Reconnect',
        body: 'Hey $first! Been meaning to say hi. How have you been?',
      ),
    );
  } else if (overdue || (daysSince != null && daysSince >= 21)) {
    options.add(
      ReachOutTextOption(
        id: 'been_a_while',
        label: 'Been a while',
        body: 'Hey $first, feels like it\'s been a minute. How are you?',
      ),
    );
  } else {
    options.add(
      ReachOutTextOption(
        id: 'check_in',
        label: 'Check in',
        body: 'Hey $first! Just thinking of you. How\'s it going?',
      ),
    );
  }

  options.add(
    ReachOutTextOption(
      id: 'catch_up',
      label: 'Catch up',
      body: 'Hi $first, would love to catch up when you have a sec. Free anytime soon?',
    ),
  );

  // Third option: light and open-ended, varies with cadence context.
  final cadence = contact.cadenceDays;
  if (cadence != null && cadence <= 14) {
    options.add(
      ReachOutTextOption(
        id: 'quick_hello',
        label: 'Quick hello',
        body: 'Hey $first! Quick hello from me. Hope you\'re doing well.',
      ),
    );
  } else {
    options.add(
      ReachOutTextOption(
        id: 'coffee',
        label: 'Hang out',
        body: 'Hey $first, want to grab time soon? No rush, just missed chatting.',
      ),
    );
  }

  return options.take(3).toList(growable: false);
}
