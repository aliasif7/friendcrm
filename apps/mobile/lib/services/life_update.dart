import '../models/contact.dart';
import 'reach_out_texts.dart';

/// Canonical API `updateType` values — keep in sync with
/// `lifeUpdateTypeEnum` in services/api (contacts + share routes).
abstract final class LifeUpdateType {
  static const newJob = 'new_job';
  static const promotion = 'promotion';
  static const anniversary = 'anniversary';
  static const birthday = 'birthday';
  static const travel = 'travel';
  static const other = 'other';

  static const values = <String>[
    newJob,
    promotion,
    anniversary,
    birthday,
    travel,
    other,
  ];
}

/// Life-update kinds: career, travel, and freeform moments (Instagram dumps, etc.).
const lifeUpdateTypes = LifeUpdateType.values;

String lifeUpdateTypeLabel(String type) {
  switch (type) {
    case LifeUpdateType.newJob:
      return 'New job';
    case LifeUpdateType.promotion:
      return 'Promotion';
    case LifeUpdateType.anniversary:
      return 'Work anniversary';
    case LifeUpdateType.birthday:
      return 'Birthday';
    case LifeUpdateType.travel:
      return 'Travel';
    case LifeUpdateType.other:
      return 'Something else';
    default:
      return 'Life update';
  }
}

/// Where a life update came from — used on the contact view timeline.
enum LifeUpdateSource { manual, linkedin, instagram }

/// Infer source from the stored [sourceUrl] (LinkedIn / Instagram / typed).
LifeUpdateSource lifeUpdateSourceFromUrl(String? sourceUrl) {
  final u = (sourceUrl ?? '').trim().toLowerCase();
  if (u.contains('linkedin.com')) return LifeUpdateSource.linkedin;
  if (u.contains('instagram.com') || u.contains('instagr.am')) {
    return LifeUpdateSource.instagram;
  }
  return LifeUpdateSource.manual;
}

String lifeUpdateSourceLabel(LifeUpdateSource source) {
  switch (source) {
    case LifeUpdateSource.linkedin:
      return 'LinkedIn';
    case LifeUpdateSource.instagram:
      return 'Instagram';
    case LifeUpdateSource.manual:
      return 'Manual';
  }
}

class ParsedLifeUpdate {
  const ParsedLifeUpdate({
    required this.updateType,
    required this.summary,
    this.sourceUrl,
    this.company,
    this.role,
    this.years,
  });

  final String updateType;
  final String summary;
  final String? sourceUrl;
  final String? company;
  final String? role;
  final int? years;
}

final _urlPattern = RegExp(
  r'https?://[^\s]+|www\.[^\s]+|linkedin\.com/[^\s]+',
  caseSensitive: false,
);

/// Pulls a LinkedIn (or other) URL out of pasted text, if any.
String? extractSourceUrl(String raw) {
  final match = _urlPattern.firstMatch(raw);
  if (match == null) return null;
  var url = match.group(0)!.replaceAll(RegExp(r'[.,;:)\]]+$'), '');
  if (!url.toLowerCase().startsWith('http')) {
    url = 'https://$url';
  }
  return url;
}

String _stripUrls(String raw) {
  return raw
      .replaceAll(_urlPattern, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Best-effort parse of pasted LinkedIn email / post / free text.
ParsedLifeUpdate parseLifeUpdatePaste(String raw) {
  final text = raw.trim();
  final sourceUrl = extractSourceUrl(text);
  final body = _stripUrls(text);
  final lower = body.toLowerCase();

  final yearsMatch = RegExp(
    r'(?:celebrating|celebrate|marking)?\s*(\d+)\s*(?:years?|yrs?)',
    caseSensitive: false,
  ).firstMatch(body);
  final years = yearsMatch == null ? null : int.tryParse(yearsMatch.group(1)!);

  String? role;
  String? company;

  final startedAs = RegExp(
    r'started (?:a new )?(?:position|role|job)?\s*(?:as\s+)?(.+?)\s+at\s+(.+)',
    caseSensitive: false,
  ).firstMatch(body);
  if (startedAs != null) {
    role = startedAs.group(1)?.trim();
    company = startedAs.group(2)?.trim().replaceAll(RegExp(r'[.!\s]+$'), '');
  }

  final newRoleAt = RegExp(
    r'(?:new (?:role|position|title)|promoted(?: to)?)\s*(?:as\s+|to\s+)?(.+?)(?:\s+at\s+(.+))?$',
    caseSensitive: false,
  ).firstMatch(body);
  if (role == null && newRoleAt != null) {
    role = newRoleAt.group(1)?.trim().replaceAll(RegExp(r'[.!\s]+$'), '');
    company ??= newRoleAt.group(2)?.trim().replaceAll(RegExp(r'[.!\s]+$'), '');
  }

  final atCompany = RegExp(
    r'\bat\s+([A-Z][\w&.\-]*(?:\s+[A-Z][\w&.\-]*){0,3})',
  ).firstMatch(body);
  company ??= atCompany?.group(1)?.trim();

  final place = _extractTravelPlace(body);

  final looksLikeTravel =
      place != null ||
      RegExp(
        r'\b(?:trip|travel(?:l?ing|ed)?|vacation|holiday|getaway|photo\s*dump|dump from|'
        r'back from|visiting|flew to|flew back|camping|camped|went to|in [a-z]{3,}\s+for)\b',
        caseSensitive: false,
      ).hasMatch(lower);

  String updateType;
  if (RegExp(
    r'\bbirthday\b|\bhappy birthday\b|\bbday\b',
    caseSensitive: false,
  ).hasMatch(lower)) {
    updateType = LifeUpdateType.birthday;
  } else if (years != null ||
      RegExp(
        r'work anniversary|years? at',
        caseSensitive: false,
      ).hasMatch(lower)) {
    updateType = LifeUpdateType.anniversary;
  } else if (RegExp(
    r'\bpromot(?:ed|ion)\b|\bnew title\b|\bdirector\b|\bmanager\b',
    caseSensitive: false,
  ).hasMatch(lower)) {
    updateType = LifeUpdateType.promotion;
  } else if (looksLikeTravel) {
    // Before new_job: "started my Bali trip" must not become a job update.
    updateType = LifeUpdateType.travel;
  } else if (RegExp(
    r'\bnew (?:job|role|position)\b|\bstarted (?:a new )?(?:position|role|job)\b|\bjoined\b|\bnow at\b',
    caseSensitive: false,
  ).hasMatch(lower)) {
    updateType = LifeUpdateType.newJob;
  } else {
    updateType = LifeUpdateType.other;
  }

  String summary;
  switch (updateType) {
    case LifeUpdateType.birthday:
      summary = 'Birthday';
    case LifeUpdateType.anniversary:
      if (years != null && company != null) {
        summary = '$years years at $company';
      } else if (years != null) {
        summary = '$years-year work anniversary';
      } else if (company != null) {
        summary = 'Work anniversary at $company';
      } else {
        summary = 'Work anniversary';
      }
    case LifeUpdateType.promotion:
      if (role != null && company != null) {
        summary = 'Promoted to $role at $company';
      } else if (role != null) {
        summary = 'Promoted to $role';
      } else if (company != null) {
        summary = 'New role at $company';
      } else {
        summary = body.isEmpty ? 'Promotion' : _clip(body, 120);
      }
    case LifeUpdateType.newJob:
      if (role != null && company != null) {
        summary = 'Started as $role at $company';
      } else if (company != null) {
        summary = 'Started at $company';
      } else if (role != null) {
        summary = 'Started as $role';
      } else {
        summary = body.isEmpty ? 'New job' : _clip(body, 120);
      }
    case LifeUpdateType.travel:
      if (place != null) {
        summary = 'Went to $place';
      } else {
        summary = body.isEmpty ? 'Travel' : _clip(body, 120);
      }
    default:
      // Freeform life moment — keep the user's words (Instagram dumps, etc.).
      summary = body.isEmpty ? 'Life update' : _clip(body, 120);
  }

  return ParsedLifeUpdate(
    updateType: updateType,
    summary: summary,
    sourceUrl: sourceUrl,
    company: company,
    role: role,
    years: years,
  );
}

const _placeStopWords = <String>{
  'a',
  'an',
  'the',
  'my',
  'our',
  'his',
  'her',
  'their',
  'with',
  'for',
  'and',
  'on',
  'this',
  'that',
  'last',
  'next',
  'yesterday',
  'today',
  'tomorrow',
};

String _trimTravelPlace(String place) {
  final kept = <String>[];
  for (final word in place.split(RegExp(r'\s+'))) {
    if (word.isEmpty) continue;
    if (_placeStopWords.contains(word.toLowerCase())) break;
    kept.add(word);
  }
  return kept.join(' ').trim();
}

String _titleCasePlace(String place) {
  return place.split(RegExp(r'\s+')).map((word) {
    if (word.isEmpty) return word;
    if (word.contains(RegExp(r'[A-Z]'))) return word;
    return word[0].toUpperCase() + word.substring(1);
  }).join(' ');
}

/// True when a saved or suggested summary does not say what happened.
bool isPlaceholderLifeUpdateSummary(String? summary) {
  final value = (summary ?? '').trim().toLowerCase();
  if (value.isEmpty) return true;
  const placeholders = <String>{
    'life update',
    'photo',
    'a photo',
    'posted a photo',
    'shared a photo',
    'posted photos',
    'shared photos',
    'a picture',
    'posted a picture',
  };
  return placeholders.contains(value);
}

const _captionStopWords = <String>{
  'they',
  'them',
  'their',
  'went',
  'with',
  'from',
  'have',
  'been',
  'this',
  'that',
  'just',
  'about',
  'photo',
  'update',
  'life',
  'said',
  'says',
};

Set<String> _captionFacts(String text) {
  return text
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((word) => word.length >= 4 && !_captionStopWords.contains(word))
      .toSet();
}

/// Keep the user's comment when a photo read drops what they typed.
String preferredLifeUpdateText({
  required String userText,
  required String suggested,
}) {
  final user = userText.trim();
  final model = suggested.trim();
  if (user.isEmpty) return model;
  if (isPlaceholderLifeUpdateSummary(model)) return user;
  final facts = _captionFacts(user);
  if (facts.isEmpty) return model;
  final haystack = model.toLowerCase();
  final kept = facts.any(haystack.contains);
  return kept ? model : user;
}

String _clip(String value, int max) {
  final cleaned = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (cleaned.length <= max) return cleaned;
  return '${cleaned.substring(0, max - 1).trimRight()}…';
}

/// Best-effort place from travel-ish paste ("Bali trip", "dump from Bali", "in Japan").
String? _extractTravelPlace(String body) {
  final patterns = <RegExp>[
    RegExp(
      r'(?:dump|photos?|pics?|recap|memories)\s+from\s+([A-Za-z][\w&.\-]*(?:\s+[A-Za-z][\w&.\-]*){0,3})',
      caseSensitive: false,
    ),
    RegExp(
      r'(?:trip|vacation|holiday|getaway|travel)\s+to\s+([A-Za-z][\w&.\-]*(?:\s+[A-Za-z][\w&.\-]*){0,3})',
      caseSensitive: false,
    ),
    RegExp(
      r'(?:went|going|flying|flew|back)\s+(?:to|from)\s+([A-Za-z][\w&.\-]*(?:\s+[A-Za-z][\w&.\-]*){0,3})',
      caseSensitive: false,
    ),
    RegExp(
      r'\bin\s+([A-Za-z][\w&.\-]*(?:\s+[A-Za-z][\w&.\-]*){0,2})\s+(?:for|on)\s+(?:a\s+)?(?:trip|vacation|holiday|week|month)',
      caseSensitive: false,
    ),
    RegExp(
      r'\b([A-Za-z][\w&.\-]*(?:\s+[A-Za-z][\w&.\-]*){0,2})\s+trip\b',
      caseSensitive: false,
    ),
  ];
  for (final pattern in patterns) {
    final match = pattern.firstMatch(body);
    var place = match?.group(1)?.trim().replaceAll(RegExp(r'[.!,;:]+$'), '');
    if (place == null) continue;
    place = place
        .replaceAll(
          RegExp(
            r'\s+(?:trip|vacation|holiday|getaway|travel)$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    place = _trimTravelPlace(place);
    if (place.length >= 2 && place.length <= 40) {
      // Avoid grabbing job-ish "at Stripe" style noise as a place.
      if (RegExp(
        r'^(a|an|the|my|our|his|her|their)$',
        caseSensitive: false,
      ).hasMatch(place)) {
        continue;
      }
      return _titleCasePlace(place);
    }
  }
  return null;
}

const _pastTenseVerbs = <String>{
  'broke',
  'went',
  'got',
  'had',
  'made',
  'took',
  'came',
  'left',
  'ran',
  'won',
  'lost',
  'saw',
  'bought',
  'sold',
  'felt',
  'became',
  'began',
  'chose',
  'drove',
  'flew',
  'forgot',
  'gave',
  'knew',
  'met',
  'paid',
  'sent',
  'spent',
  'stood',
  'told',
  'thought',
  'wore',
  'wrote',
  'woke',
  'found',
  'kept',
  'held',
  'built',
  'cut',
  'put',
  'set',
  'shut',
  'hit',
  'let',
  'quit',
  'read',
  'said',
  'sat',
  'started',
  'moved',
  'adopted',
  'finished',
  'passed',
  'joined',
  'graduated',
  'married',
  'engaged',
  'visited',
  'fixed',
  'opened',
  'closed',
  'launched',
  'published',
  'released',
  'accepted',
  'celebrated',
  'returned',
  'arrived',
  'traveled',
  'travelled',
};

String _lowerFirst(String value) {
  if (value.isEmpty) return value;
  return value[0].toLowerCase() + value.substring(1);
}

String _toSecondPerson(String summary) {
  var s = summary
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'[.!?]+$'), '');
  s = s.replaceFirst(RegExp(r'^(she|he|they)\s+', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'\bthemselves\b', caseSensitive: false), 'yourself');
  s = s.replaceAll(RegExp(r'\bherself\b', caseSensitive: false), 'yourself');
  s = s.replaceAll(RegExp(r'\bhimself\b', caseSensitive: false), 'yourself');
  s = s.replaceAll(RegExp(r'\btheir\b', caseSensitive: false), 'your');
  s = s.replaceAll(RegExp(r'\btheirs\b', caseSensitive: false), 'yours');
  s = s.replaceAll(RegExp(r'\bthem\b', caseSensitive: false), 'you');
  s = s.replaceAll(RegExp(r'\bthey\b', caseSensitive: false), 'you');
  s = s.replaceAll(RegExp(r'\bher\b', caseSensitive: false), 'your');
  s = s.replaceAll(RegExp(r'\bhis\b', caseSensitive: false), 'your');
  s = s.replaceAll(RegExp(r'\bshe\b', caseSensitive: false), 'you');
  s = s.replaceAll(RegExp(r'\bhe\b', caseSensitive: false), 'you');
  return s;
}

bool _looksLikeVerbPhrase(String summary) {
  final first = summary.split(RegExp(r'\s+')).first.toLowerCase();
  if (first.isEmpty) return false;
  if (_pastTenseVerbs.contains(first)) return true;
  return first.endsWith('ed') && first.length > 3;
}

/// Turn a stored update into a spoken clause such as "you broke your nail".
String spokenUpdateMention(String summary) {
  final rewritten = _toSecondPerson(summary);
  if (rewritten.isEmpty) return 'your latest update';
  final lower = _lowerFirst(rewritten);
  if (RegExp(
    r'^(you|your|yours)\b',
    caseSensitive: false,
  ).hasMatch(rewritten)) {
    return lower;
  }
  if (_looksLikeVerbPhrase(rewritten)) return 'you $lower';
  return 'your $lower';
}

ReachOutTextOption beenAMinuteDraft(Contact contact) {
  final first = firstNameOf(contact.name);
  return ReachOutTextOption(
    id: 'been_a_minute',
    label: 'Been a minute',
    body: 'Hey $first, it\'s been a minute. How have you been?',
  );
}

String _updateLabel(ParsedLifeUpdate update) {
  switch (update.updateType) {
    case LifeUpdateType.newJob:
      return update.company != null ? 'About ${update.company}' : 'New job';
    case LifeUpdateType.promotion:
      return update.role != null ? 'About ${update.role}' : 'Promotion';
    case LifeUpdateType.anniversary:
      return update.years != null ? '${update.years} years' : 'Anniversary';
    case LifeUpdateType.birthday:
      return 'Birthday';
    case LifeUpdateType.travel:
      return 'The trip';
    default:
      return 'Your update';
  }
}

/// Builds SMS options from a logged life update: generic hello + update-tied drafts.
List<ReachOutTextOption> buildLifeUpdateTexts(
  Contact contact,
  ParsedLifeUpdate update,
) {
  final first = firstNameOf(contact.name);
  final company = update.company;
  final role = update.role;
  final years = update.years;
  final label = _updateLabel(update);

  final List<ReachOutTextOption> tied;
  switch (update.updateType) {
    case LifeUpdateType.birthday:
      tied = [
        ReachOutTextOption(
          id: 'bday_warm',
          label: label,
          body:
              'Happy birthday $first! Hope you\'re doing something fun today. We\'re overdue for a catch-up.',
        ),
        ReachOutTextOption(
          id: 'bday_short',
          label: 'Birthday hello',
          body: 'Happy birthday $first! Hope it\'s a great one.',
        ),
      ];
    case LifeUpdateType.anniversary:
      final yearsBit = years == null ? 'the anniversary' : '$years years';
      final atBit = company == null ? '' : ' at $company';
      tied = [
        ReachOutTextOption(
          id: 'anniv_congrats',
          label: label,
          body:
              'Hey $first, saw you\'re celebrating $yearsBit$atBit. That\'s awesome. What\'s been the best part lately?',
        ),
        ReachOutTextOption(
          id: 'anniv_catchup',
          label: 'Anniversary catch-up',
          body:
              'Hey $first, congrats on $yearsBit$atBit. Coffee soon to celebrate?',
        ),
      ];
    case LifeUpdateType.promotion:
      final roleBit = role ?? 'the new role';
      final atBit = company == null ? '' : ' at $company';
      tied = [
        ReachOutTextOption(
          id: 'promo_congrats',
          label: label,
          body:
              'Hey $first, just saw the news about $roleBit$atBit. Congrats, well deserved. Coffee soon?',
        ),
        ReachOutTextOption(
          id: 'promo_proud',
          label: 'Proud of you',
          body:
              'Just saw you\'re $roleBit$atBit now, $first. Congrats. Proud of you.',
        ),
      ];
    case LifeUpdateType.newJob:
      final String detail;
      if (role != null && company != null) {
        detail = '$role at $company';
      } else if (company != null) {
        detail = company;
      } else if (role != null) {
        detail = role;
      } else {
        final s = update.summary.trim();
        detail = s.isNotEmpty ? s : 'the new gig';
      }
      tied = [
        ReachOutTextOption(
          id: 'job_congrats',
          label: label,
          body:
              'Hey $first! Just saw you\'re at $detail now, huge congrats. Would love to hear how it\'s going.',
        ),
        ReachOutTextOption(
          id: 'job_catchup',
          label: 'Ask about it',
          body:
              'Hey $first, saw the $detail news. Want to catch up soon and tell me about it?',
        ),
      ];
    case LifeUpdateType.travel:
      final mention = spokenUpdateMention(update.summary);
      tied = [
        ReachOutTextOption(
          id: 'travel_saw',
          label: label,
          body:
              'Hey $first! I saw $mention. Looks amazing. Would love to hear the highlights.',
        ),
        ReachOutTextOption(
          id: 'travel_catchup',
          label: 'Ask about it',
          body: 'Hey $first, I saw $mention. Coffee soon so I can hear about it?',
        ),
      ];
    default:
      final mention = spokenUpdateMention(update.summary);
      tied = [
        ReachOutTextOption(
          id: 'other_saw',
          label: label,
          body: 'Hey $first! I saw $mention. Would love to hear more.',
        ),
        ReachOutTextOption(
          id: 'other_catchup',
          label: 'Ask about it',
          body: 'Hey $first, I saw $mention. Free to catch up soon?',
        ),
      ];
  }

  return [beenAMinuteDraft(contact), ...tied].take(3).toList(growable: false);
}

/// Turns a saved timeline life update into draft input (re-parses role/company when possible).
ParsedLifeUpdate parsedLifeUpdateFromEvent(ReachOutEvent event) {
  final summary = event.note?.trim() ?? '';
  final updateType = event.updateType ?? LifeUpdateType.other;
  final enriched = summary.isEmpty
      ? const ParsedLifeUpdate(updateType: LifeUpdateType.other, summary: '')
      : parseLifeUpdatePaste(summary);
  return ParsedLifeUpdate(
    updateType: updateType,
    summary: summary.isNotEmpty ? summary : enriched.summary,
    sourceUrl: event.sourceUrl ?? enriched.sourceUrl,
    company: enriched.company,
    role: enriched.role,
    years: enriched.years,
  );
}

