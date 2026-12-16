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

/// Three short, warm starters tailored to a life update.
List<ReachOutTextOption> buildLifeUpdateTexts(
  Contact contact,
  ParsedLifeUpdate update,
) {
  final first = firstNameOf(contact.name);
  final note = _personalNote(contact);
  final company = update.company;
  final role = update.role;
  final years = update.years;

  switch (update.updateType) {
    case 'birthday':
      return [
        ReachOutTextOption(
          id: 'bday_warm',
          label: 'Birthday',
          body: note == null
              ? 'Happy birthday $first! Hope you\'re doing something fun today. We\'re overdue for a catch-up.'
              : 'Happy birthday $first! Hope you\'re doing something fun today. Miss our $note energy.',
        ),
        ReachOutTextOption(
          id: 'bday_short',
          label: 'Short hello',
          body: 'Happy birthday $first! Hope it\'s a great one.',
        ),
        ReachOutTextOption(
          id: 'bday_catchup',
          label: 'Catch up',
          body: 'Happy birthday $first! Would love to catch up soon if you\'re free.',
        ),
      ];
    case 'anniversary':
      final yearsBit = years == null ? 'the anniversary' : '$years years';
      final atBit = company == null ? '' : ' at $company';
      return [
        ReachOutTextOption(
          id: 'anniv_congrats',
          label: 'Congrats',
          body:
              'Hey $first, $yearsBit$atBit, that\'s awesome. Hope you\'re still loving it. What\'s been the best part lately?',
        ),
        ReachOutTextOption(
          id: 'anniv_short',
          label: 'Short hello',
          body: 'Congrats on $yearsBit$atBit, $first! Really cool to see.',
        ),
        ReachOutTextOption(
          id: 'anniv_catchup',
          label: 'Catch up',
          body: note == null
              ? 'Hey $first, saw the work anniversary news. Coffee soon to celebrate?'
              : 'Hey $first, saw the work anniversary news. Still think about $note. Coffee soon?',
        ),
      ];
    case 'promotion':
      final roleBit = role ?? 'the new role';
      final atBit = company == null ? '' : ' at $company';
      return [
        ReachOutTextOption(
          id: 'promo_congrats',
          label: 'Congrats',
          body: note == null
              ? 'Hey $first, congrats on $roleBit$atBit! Well deserved. Coffee soon?'
              : 'Hey $first, congrats on $roleBit$atBit! Well deserved. You were great at $note. Coffee soon?',
        ),
        ReachOutTextOption(
          id: 'promo_short',
          label: 'Short hello',
          body: 'Congrats on $roleBit$atBit, $first! So happy for you.',
        ),
        ReachOutTextOption(
          id: 'promo_proud',
          label: 'Proud of you',
          body: 'Just saw the news, $first. Congrats on $roleBit$atBit. Proud of you.',
        ),
      ];
    case 'new_job':
      final roleBit = role;
      final atBit = company ?? 'the new gig';
      final detail = roleBit == null ? atBit : '$roleBit at $atBit';
      return [
        ReachOutTextOption(
          id: 'job_congrats',
          label: 'Congrats',
          body: note == null
              ? 'Hey $first! Just saw you\'re at $detail now, huge congrats. Would love to hear how it\'s going.'
              : 'Hey $first! Just saw you\'re at $detail now, huge congrats. Still into $note? Would love to hear how it\'s going.',
        ),
        ReachOutTextOption(
          id: 'job_short',
          label: 'Short hello',
          body: 'Congrats on the new role at $atBit, $first! Exciting news.',
        ),
        ReachOutTextOption(
          id: 'job_catchup',
          label: 'Catch up',
          body: 'Hey $first, saw the $detail news. Want to catch up soon and tell me about it?',
        ),
      ];
    default:
      final snippet = update.summary;
      return [
        ReachOutTextOption(
          id: 'other_saw',
          label: 'Saw the news',
          body: 'Hey $first! Just saw: $snippet. Congrats, would love to hear more.',
        ),
        ReachOutTextOption(
          id: 'other_short',
          label: 'Short hello',
          body: 'Hey $first, saw your update. Congrats!',
        ),
        ReachOutTextOption(
          id: 'other_catchup',
          label: 'Catch up',
          body: note == null
              ? 'Hey $first, saw your latest update. Free to catch up soon?'
              : 'Hey $first, saw your latest update. Still smiling about $note. Catch up soon?',
        ),
      ];
  }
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
