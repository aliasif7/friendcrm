import '../models/contact.dart';
import 'reach_out_texts.dart';

/// Supported life-update kinds for LinkedIn Phase 1 (manual paste).
const lifeUpdateTypes = <String>[
  'new_job',
  'promotion',
  'anniversary',
  'birthday',
  'other',
];

String lifeUpdateTypeLabel(String type) {
  switch (type) {
    case 'new_job':
      return 'New job';
    case 'promotion':
      return 'Promotion';
    case 'anniversary':
      return 'Work anniversary';
    case 'birthday':
      return 'Birthday';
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
  return raw.replaceAll(_urlPattern, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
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

  String updateType;
  if (RegExp(r'\bbirthday\b|\bhappy birthday\b|\bbday\b', caseSensitive: false)
      .hasMatch(lower)) {
    updateType = 'birthday';
  } else if (years != null ||
      RegExp(r'work anniversary|years? at', caseSensitive: false).hasMatch(lower)) {
    updateType = 'anniversary';
  } else if (RegExp(
    r'\bpromot(?:ed|ion)\b|\bnew title\b|\bdirector\b|\bmanager\b',
    caseSensitive: false,
  ).hasMatch(lower)) {
    updateType = 'promotion';
  } else if (RegExp(
    r'\bnew (?:job|role|position)\b|\bstarted\b|\bjoined\b|\bnow at\b',
    caseSensitive: false,
  ).hasMatch(lower)) {
    updateType = 'new_job';
  } else {
    updateType = 'other';
  }

  String summary;
  switch (updateType) {
    case 'birthday':
      summary = 'Birthday';
    case 'anniversary':
      if (years != null && company != null) {
        summary = '$years years at $company';
      } else if (years != null) {
        summary = '$years-year work anniversary';
      } else if (company != null) {
        summary = 'Work anniversary at $company';
      } else {
        summary = 'Work anniversary';
      }
    case 'promotion':
      if (role != null && company != null) {
        summary = 'Promoted to $role at $company';
      } else if (role != null) {
        summary = 'Promoted to $role';
      } else if (company != null) {
        summary = 'New role at $company';
      } else {
        summary = body.isEmpty ? 'Promotion' : _clip(body, 120);
      }
    case 'new_job':
      if (role != null && company != null) {
        summary = 'Started as $role at $company';
      } else if (company != null) {
        summary = 'Started at $company';
      } else if (role != null) {
        summary = 'Started as $role';
      } else {
        summary = body.isEmpty ? 'New job' : _clip(body, 120);
      }
    default:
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

String _clip(String value, int max) {
  final cleaned = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (cleaned.length <= max) return cleaned;
  return '${cleaned.substring(0, max - 1).trimRight()}…';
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
    case 'new_job':
      return update.company != null ? 'About ${update.company}' : 'New job';
    case 'promotion':
      return update.role != null ? 'About ${update.role}' : 'Promotion';
    case 'anniversary':
      return update.years != null ? '${update.years} years' : 'Anniversary';
    case 'birthday':
      return 'Birthday';
    default:
      final s = update.summary.trim();
      if (s.isEmpty) return 'Your update';
      return s.length <= 28 ? s : '${s.substring(0, 27).trimRight()}…';
  }
}

/// Always: (1) been-a-minute default, then (2–3) drafts that name the life update.
List<ReachOutTextOption> buildLifeUpdateTexts(
  Contact contact,
  ParsedLifeUpdate update,
) {
  final first = firstNameOf(contact.name);
  final note = _personalNote(contact);
  final company = update.company;
  final role = update.role;
  final years = update.years;
  final label = _updateLabel(update);

  final List<ReachOutTextOption> tied;
  switch (update.updateType) {
    case 'birthday':
      tied = [
        ReachOutTextOption(
          id: 'bday_warm',
          label: label,
          body: note == null
              ? 'Happy birthday $first! Hope you\'re doing something fun today. We\'re overdue for a catch-up.'
              : 'Happy birthday $first! Hope you\'re doing something fun today. Miss our $note energy.',
        ),
        ReachOutTextOption(
          id: 'bday_short',
          label: 'Birthday hello',
          body: 'Happy birthday $first! Hope it\'s a great one.',
        ),
      ];
    case 'anniversary':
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
          body: note == null
              ? 'Hey $first, congrats on $yearsBit$atBit. Coffee soon to celebrate?'
              : 'Hey $first, congrats on $yearsBit$atBit. Still think about $note. Coffee soon to celebrate?',
        ),
      ];
    case 'promotion':
      final roleBit = role ?? 'the new role';
      final atBit = company == null ? '' : ' at $company';
      tied = [
        ReachOutTextOption(
          id: 'promo_congrats',
          label: label,
          body: note == null
              ? 'Hey $first, just saw the news about $roleBit$atBit. Congrats, well deserved. Coffee soon?'
              : 'Hey $first, just saw the news about $roleBit$atBit. Congrats, well deserved. You were great at $note. Coffee soon?',
        ),
        ReachOutTextOption(
          id: 'promo_proud',
          label: 'Proud of you',
          body: 'Just saw you\'re $roleBit$atBit now, $first. Congrats. Proud of you.',
        ),
      ];
    case 'new_job':
      final roleBit = role;
      final atBit = company ?? 'the new gig';
      final detail = roleBit == null ? atBit : '$roleBit at $atBit';
      tied = [
        ReachOutTextOption(
          id: 'job_congrats',
          label: label,
          body: note == null
              ? 'Hey $first! Just saw you\'re at $detail now, huge congrats. Would love to hear how it\'s going.'
              : 'Hey $first! Just saw you\'re at $detail now, huge congrats. Still into $note? Would love to hear how it\'s going.',
        ),
        ReachOutTextOption(
          id: 'job_catchup',
          label: 'Ask about it',
          body: 'Hey $first, saw the $detail news. Want to catch up soon and tell me about it?',
        ),
      ];
    default:
      final snippet = update.summary;
      tied = [
        ReachOutTextOption(
          id: 'other_saw',
          label: label,
          body: 'Hey $first! Just saw your update ($snippet). Congrats, would love to hear more.',
        ),
        ReachOutTextOption(
          id: 'other_catchup',
          label: 'Ask about it',
          body: note == null
              ? 'Hey $first, saw this: $snippet. Free to catch up soon?'
              : 'Hey $first, saw this: $snippet. Still smiling about $note. Catch up soon?',
        ),
      ];
  }

  return [beenAMinuteDraft(contact), ...tied].take(3).toList(growable: false);
}

String? _personalNote(Contact contact) {
  String? pick(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty || cleaned.length > 40) return null;
    if (cleaned.contains('@') || cleaned.contains('http')) return null;
    return cleaned;
  }

  return pick(contact.howYouKnowThem) ?? pick(contact.notes);
}
