import { Contact } from "@prisma/client";
import type { LifeUpdateDraftInput, MessageDraftOption } from "./messageDraftTypes";

export type { LifeUpdateDraftInput, MessageDraftOption };

function firstNameOf(name: string): string {
  const token = name.trim().split(/\s+/)[0];
  return token || "there";
}

const PAST_TENSE_VERBS = new Set([
  "broke",
  "went",
  "got",
  "had",
  "made",
  "took",
  "came",
  "left",
  "ran",
  "won",
  "lost",
  "saw",
  "bought",
  "sold",
  "felt",
  "became",
  "began",
  "chose",
  "drove",
  "flew",
  "forgot",
  "gave",
  "knew",
  "met",
  "paid",
  "sent",
  "spent",
  "stood",
  "told",
  "thought",
  "wore",
  "wrote",
  "woke",
  "found",
  "kept",
  "held",
  "built",
  "cut",
  "put",
  "set",
  "shut",
  "hit",
  "let",
  "quit",
  "read",
  "said",
  "sat",
  "started",
  "moved",
  "adopted",
  "finished",
  "passed",
  "joined",
  "graduated",
  "married",
  "engaged",
  "visited",
  "fixed",
  "opened",
  "closed",
  "launched",
  "published",
  "released",
  "accepted",
  "celebrated",
  "returned",
  "arrived",
  "traveled",
  "travelled",
]);

function lowerFirst(value: string): string {
  if (!value) return value;
  return value.charAt(0).toLowerCase() + value.slice(1);
}

/** Rewrite a logged note so it can be spoken to the friend. */
function toSecondPerson(summary: string): string {
  let s = summary.replace(/\s+/g, " ").trim().replace(/[.!?]+$/, "");
  s = s.replace(/^(she|he|they)\s+/i, "");
  s = s.replace(/\bthemselves\b/gi, "yourself");
  s = s.replace(/\bherself\b/gi, "yourself");
  s = s.replace(/\bhimself\b/gi, "yourself");
  s = s.replace(/\btheir\b/gi, "your");
  s = s.replace(/\btheirs\b/gi, "yours");
  s = s.replace(/\bthem\b/gi, "you");
  s = s.replace(/\bthey\b/gi, "you");
  s = s.replace(/\bher\b/gi, "your");
  s = s.replace(/\bhis\b/gi, "your");
  s = s.replace(/\bshe\b/gi, "you");
  s = s.replace(/\bhe\b/gi, "you");
  return s;
}

function looksLikeVerbPhrase(summary: string): boolean {
  const first = summary.split(/\s+/)[0]?.toLowerCase() ?? "";
  if (!first) return false;
  if (PAST_TENSE_VERBS.has(first)) return true;
  return first.endsWith("ed") && first.length > 3;
}

/**
 * Turn a stored update into a spoken clause: "you broke your nail…"
 * or "your new apartment…", never a raw parenthetical quote.
 */
export function spokenUpdateMention(summary: string): string {
  const rewritten = toSecondPerson(summary);
  if (!rewritten) return "your latest update";
  const lower = lowerFirst(rewritten);
  if (/^(you|your|yours)\b/i.test(rewritten)) return lower;
  if (looksLikeVerbPhrase(rewritten)) return `you ${lower}`;
  return `your ${lower}`;
}

const PLACEHOLDER_CONTEXT = new Set([
  "from your phone",
  "imported from contacts",
  "imported from phone",
  "phone contact",
  "from contacts",
]);

function cleanContext(raw: string | null | undefined, max = 180): string | null {
  if (!raw) return null;
  const cleaned = raw.replace(/\s+/g, " ").trim();
  if (!cleaned) return null;
  if (PLACEHOLDER_CONTEXT.has(cleaned.toLowerCase())) return null;
  if (cleaned.includes("@") || /https?:\/\//i.test(cleaned)) return null;
  return cleaned.length > max ? cleaned.slice(0, max).trim() : cleaned;
}

/** Private background for the model. Import placeholders are omitted. */
export function draftContextForPrompt(contact: Contact): {
  howYouKnowThem: string | null;
  notes: string | null;
} {
  return {
    howYouKnowThem: cleanContext(contact.howYouKnowThem),
    notes: cleanContext(contact.notes),
  };
}

export function personalNoteForPrompt(contact: Contact): string | null {
  const context = draftContextForPrompt(contact);
  return context.howYouKnowThem || context.notes;
}

/** Always-on default: generic check-in, not tied to the life update. */
export function beenAMinuteDraft(contact: Contact): MessageDraftOption {
  const first = firstNameOf(contact.name);
  return {
    id: "been_a_minute",
    label: "Been a minute",
    body: `Hey ${first}, it's been a minute. How have you been?`,
  };
}

function updateLabel(update: LifeUpdateDraftInput): string {
  switch (update.updateType) {
    case "new_job":
      return update.company ? `About ${update.company}` : "New job";
    case "promotion":
      return update.role ? `About ${update.role}` : "Promotion";
    case "anniversary":
      return update.years != null ? `${update.years} years` : "Anniversary";
    case "birthday":
      return "Birthday";
    case "travel":
      return "The trip";
    default:
      return "Your update";
  }
}

/** Two update-tied drafts (no been-a-minute). */
function updateTiedDrafts(
  contact: Contact,
  update: LifeUpdateDraftInput,
): MessageDraftOption[] {
  const first = firstNameOf(contact.name);
  const company = update.company?.trim() || null;
  const role = update.role?.trim() || null;
  const years = update.years ?? null;
  const label = updateLabel(update);

  switch (update.updateType) {
    case "birthday":
      return [
        {
          id: "bday_warm",
          label,
          body: `Happy birthday ${first}! Hope you're doing something fun today. We're overdue for a catch-up.`,
        },
        {
          id: "bday_short",
          label: "Birthday hello",
          body: `Happy birthday ${first}! Hope it's a great one.`,
        },
      ];
    case "anniversary": {
      const yearsBit = years == null ? "the anniversary" : `${years} years`;
      const atBit = company ? ` at ${company}` : "";
      return [
        {
          id: "anniv_congrats",
          label,
          body: `Hey ${first}, saw you're celebrating ${yearsBit}${atBit}. That's awesome. What's been the best part lately?`,
        },
        {
          id: "anniv_catchup",
          label: "Anniversary catch-up",
          body: `Hey ${first}, congrats on ${yearsBit}${atBit}. Coffee soon to celebrate?`,
        },
      ];
    }
    case "promotion": {
      const roleBit = role || "the new role";
      const atBit = company ? ` at ${company}` : "";
      return [
        {
          id: "promo_congrats",
          label,
          body: `Hey ${first}, just saw the news about ${roleBit}${atBit}. Congrats, well deserved. Coffee soon?`,
        },
        {
          id: "promo_proud",
          label: "Proud of you",
          body: `Just saw you're ${roleBit}${atBit} now, ${first}. Congrats. Proud of you.`,
        },
      ];
    }
    case "new_job": {
      const atBit = company || "the new gig";
      const detail = role ? `${role} at ${atBit}` : atBit;
      return [
        {
          id: "job_congrats",
          label,
          body: `Hey ${first}! Just saw you're at ${detail} now, huge congrats. Would love to hear how it's going.`,
        },
        {
          id: "job_catchup",
          label: "Ask about it",
          body: `Hey ${first}, saw the ${detail} news. Want to catch up soon and tell me about it?`,
        },
      ];
    }
    case "travel": {
      const mention = spokenUpdateMention(update.summary);
      return [
        {
          id: "travel_saw",
          label,
          body: `Hey ${first}! I saw ${mention}. Looks amazing. Would love to hear the highlights.`,
        },
        {
          id: "travel_catchup",
          label: "Ask about it",
          body: `Hey ${first}, I saw ${mention}. Coffee soon so I can hear about it?`,
        },
      ];
    }
    default: {
      const mention = spokenUpdateMention(update.summary);
      return [
        {
          id: "other_saw",
          label,
          body: `Hey ${first}! I saw ${mention}. Would love to hear more.`,
        },
        {
          id: "other_catchup",
          label: "Ask about it",
          body: `Hey ${first}, I saw ${mention}. Free to catch up soon?`,
        },
      ];
    }
  }
}

/**
 * Always: (1) been-a-minute default, then (2–3) drafts that name the life update.
 */
export function templateLifeUpdateDrafts(
  contact: Contact,
  update: LifeUpdateDraftInput,
): MessageDraftOption[] {
  return [beenAMinuteDraft(contact), ...updateTiedDrafts(contact, update)].slice(
    0,
    3,
  );
}

/**
 * Merge AI customs with the fixed been-a-minute default first.
 * Customs must reference the update; fill from templates if AI undersupplies.
 */
export function mergeWithBeenAMinute(
  contact: Contact,
  update: LifeUpdateDraftInput,
  custom: MessageDraftOption[],
): MessageDraftOption[] {
  const defaultOpt = beenAMinuteDraft(contact);
  const tiedFallback = updateTiedDrafts(contact, update);
  const customs = custom
    .filter((o) => {
      const body = o.body.toLowerCase();
      return (
        !body.includes("been a minute") &&
        o.body.trim().length > 0 &&
        !draftLooksUnnatural(o.body, update.summary) &&
        !draftMentionsPrivateContext(o.body, contact)
      );
    })
    .slice(0, 2)
    .map((o, i) => ({
      ...o,
      id: o.id || `ai_update_${i + 1}`,
      label: friendlyDraftLabel(o.label, updateLabel(update)),
    }));

  while (customs.length < 2) {
    const next = tiedFallback[customs.length];
    if (!next) break;
    customs.push(next);
  }

  return [defaultOpt, ...customs].slice(0, 3);
}

/** True when a draft quotes the raw update or uses stiff "saw this:" phrasing. */
export function draftLooksUnnatural(body: string, summary: string): boolean {
  if (/\bsaw this:/i.test(body)) return true;
  const trimmed = summary.trim();
  if (!trimmed) return false;
  if (body.includes(`(${trimmed})`)) return true;
  if (trimmed.length > 28) {
    const clipped = `${trimmed.slice(0, 27).trim()}…`;
    if (body.includes(clipped) || body.includes(`${clipped.replace("…", "...")}`)) {
      return true;
    }
  }
  return false;
}

/** True when a draft pastes app metadata or a label that does not belong in a text. */
export function draftMentionsPrivateContext(
  body: string,
  contact: Contact,
): boolean {
  const lower = body.toLowerCase();
  if (lower.includes("from your phone")) return true;
  if (lower.includes("imported from")) return true;
  const how = contact.howYouKnowThem?.replace(/\s+/g, " ").trim().toLowerCase();
  if (how && PLACEHOLDER_CONTEXT.has(how) && lower.includes(how)) return true;
  return false;
}

/** Fallback reach-out texts. Generic on purpose: never paste saved labels. */
export function templateReachOutDrafts(contact: Contact): MessageDraftOption[] {
  const first = firstNameOf(contact.name);
  const neverTalked = !contact.lastContactedAt;
  const options: MessageDraftOption[] = [
    neverTalked
      ? {
          id: "reconnect",
          label: "Reconnect",
          body: `Hey ${first}! Been meaning to say hi. How have you been?`,
        }
      : {
          id: "check_in",
          label: "Check in",
          body: `Hey ${first}! Just thinking of you. How's it going?`,
        },
    {
      id: "catch_up",
      label: "Catch up",
      body: `Hi ${first}, would love to catch up when you have a sec. Free anytime soon?`,
    },
    {
      id: "coffee",
      label: "Hang out",
      body: `Hey ${first}, want to grab time soon? No rush, just missed chatting.`,
    },
  ];
  return options;
}

export function buildReachOutDraftPrompt(contact: Contact): string {
  const context = draftContextForPrompt(contact);
  const last = contact.lastContactedAt
    ? contact.lastContactedAt.toISOString().slice(0, 10)
    : "never noted";
  return `Write exactly 3 short SMS texts the user could send to a friend they want to stay close with.

Friend name: ${contact.name}
Last conversation noted: ${last}
How they know them: ${context.howYouKnowThem || "(none)"}
Notes: ${context.notes || "(none)"}

Rules:
- Write ordinary spoken sentences a person would actually send
- Warm, casual, short: 1 to 2 sentences each
- Read each draft back. If it would confuse the friend or does not make sense, rewrite it
- Make the 3 drafts feel a little different: one easy hello, one catch-up, one light plan
- How-they-know-them and notes are private background. Mention a detail only if a friend would naturally say it out loud
- Never paste a saved label into a sentence. "Still smiling about From your phone" is wrong
- Never mention how the contact was saved, imported, reminders, or the app
- If there is no real shared detail, keep the text general and friendly
- No corporate tone, no "I hope this message finds you well", no em dashes
- Label should be a short human phrase such as "Reconnect", "Catch up", or "Hang out"

Good:
- "Hey Zahra! Been meaning to say hi. How have you been?"
- "Hey Zahra, want to grab time soon? No rush."

Bad:
- "Hey Zahra! Still smiling about From your phone. Want to catch up soon?"
- "Hey Zahra, still into Old coworker from Acme?"

Return ONLY valid JSON of the form:
{"options":[{"label":"...","body":"..."},{"label":"...","body":"..."},{"label":"...","body":"..."}]}`;
}

function friendlyDraftLabel(label: string | undefined, fallback: string): string {
  const trimmed = (label ?? "").trim();
  if (!trimmed) return fallback;
  if (trimmed.includes("…") || trimmed.includes("...")) return fallback;
  return trimmed.slice(0, 40);
}

export function buildMessageDraftPrompt(
  contact: Contact,
  update: LifeUpdateDraftInput,
): string {
  const context = draftContextForPrompt(contact);
  return `Write exactly 2 short SMS texts inspired by the description the user saved for a friend.
We already add a separate generic "it's been a minute" hello. Do NOT write that.

Friend name: ${contact.name}
Update type: ${update.updateType}
Description: ${update.summary}
${update.role ? `Role: ${update.role}` : ""}
${update.company ? `Company: ${update.company}` : ""}
${update.years != null ? `Years: ${update.years}` : ""}
How they know them: ${context.howYouKnowThem || "(none)"}
Notes: ${context.notes || "(none)"}

Rules:
- Write ordinary spoken sentences a person would actually send, as if texting this friend
- Warm, specific, casual, short: 1 to 3 sentences each
- Read each draft back. If a sentence would sound strange or confusing to the friend, rewrite it
- EVERY message MUST mention this description in natural speech (role, company, years, birthday, or what happened) so it is obvious why this draft exists
- Do not call it a life update, and do not mention an update type
- Speak TO the friend in second person ("you", "your"). If the summary is written in third person, rewrite it. Example: "Broke her nail and then fixed it" becomes "you broke your nail and then fixed it"
- NEVER paste the raw update in parentheses
- NEVER use stiff lead-ins like "saw this:", "Just saw your update (", or a quoted fragment of the note
- NEVER clip the update into a fragment or add an ellipsis
- Label should be a short human phrase (e.g. "About Stripe", "Birthday", "Your update", "Ask about it"), never a truncated copy of the summary
- How-they-know-them and notes are private background. Mention a detail only if it sounds natural in a text. Never paste a saved label into a sentence
- Never mention how the contact was saved, imported, or "from your phone"
- No corporate tone, no "I hope this message finds you well", no em dashes
- No generic "been a minute" / "how have you been" only messages
- End with a light optional hook (question or catch-up), never pressure

Good:
- "Hey Aeshnah, I saw you broke your nail and then fixed it. How is it now?"
- "Hey Aeshnah! Heard you got that nail fixed. Would love to hear how it went."

Bad:
- "Hey Aeshnah! Just saw your update (Broke her nail and then fixed it). Would love to hear more."
- "Hey Aeshnah, saw this: Broke her nail and then fixed it. Still smiling about hinge. Catch up soon?"
- "Hey Aeshnah! Still smiling about From your phone. Want to catch up soon?"

Return ONLY valid JSON of the form:
{"options":[{"label":"...","body":"..."},{"label":"...","body":"..."}]}`;
}
