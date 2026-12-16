import { Contact } from "@prisma/client";
import type { LifeUpdateDraftInput, MessageDraftOption } from "./messageDraftTypes";

export type { LifeUpdateDraftInput, MessageDraftOption };

function firstNameOf(name: string): string {
  const token = name.trim().split(/\s+/)[0];
  return token || "there";
}

function personalNote(contact: Contact): string | null {
  const pick = (raw: string | null | undefined) => {
    if (!raw) return null;
    const cleaned = raw.replace(/\s+/g, " ").trim();
    if (!cleaned || cleaned.length > 40) return null;
    if (cleaned.includes("@") || cleaned.includes("http")) return null;
    return cleaned;
  };
  return pick(contact.howYouKnowThem) || pick(contact.notes);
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
    case "travel": {
      const s = update.summary.trim();
      if (s.toLowerCase().startsWith("went to ") && s.length > 8) {
        return s.slice(8).trim();
      }
      return s.length <= 28 ? s || "Travel" : `${s.slice(0, 27).trim()}…`;
    }
    default: {
      const s = update.summary.trim();
      return s.length <= 28 ? s || "Your update" : `${s.slice(0, 27).trim()}…`;
    }
  }
}

/** Two update-tied drafts (no been-a-minute). */
function updateTiedDrafts(
  contact: Contact,
  update: LifeUpdateDraftInput,
): MessageDraftOption[] {
  const first = firstNameOf(contact.name);
  const note = personalNote(contact);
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
          body: note
            ? `Happy birthday ${first}! Hope you're doing something fun today. Miss our ${note} energy.`
            : `Happy birthday ${first}! Hope you're doing something fun today. We're overdue for a catch-up.`,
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
          body: note
            ? `Hey ${first}, congrats on ${yearsBit}${atBit}. Still think about ${note}. Coffee soon to celebrate?`
            : `Hey ${first}, congrats on ${yearsBit}${atBit}. Coffee soon to celebrate?`,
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
          body: note
            ? `Hey ${first}, just saw the news about ${roleBit}${atBit}. Congrats, well deserved. You were great at ${note}. Coffee soon?`
            : `Hey ${first}, just saw the news about ${roleBit}${atBit}. Congrats, well deserved. Coffee soon?`,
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
          body: note
            ? `Hey ${first}! Just saw you're at ${detail} now, huge congrats. Still into ${note}? Would love to hear how it's going.`
            : `Hey ${first}! Just saw you're at ${detail} now, huge congrats. Would love to hear how it's going.`,
        },
        {
          id: "job_catchup",
          label: "Ask about it",
          body: `Hey ${first}, saw the ${detail} news. Want to catch up soon and tell me about it?`,
        },
      ];
    }
    case "travel":
      return [
        {
          id: "travel_saw",
          label,
          body: `Hey ${first}! Just saw your trip (${update.summary}). Looks amazing. Would love to hear the highlights.`,
        },
        {
          id: "travel_catchup",
          label: "Ask about it",
          body: note
            ? `Hey ${first}, saw you were traveling (${update.summary}). Still smiling about ${note}. Catch up soon?`
            : `Hey ${first}, saw you were traveling (${update.summary}). Coffee soon so I can hear about it?`,
        },
      ];
    default:
      return [
        {
          id: "other_saw",
          label,
          body: `Hey ${first}! Just saw your update (${update.summary}). Would love to hear more.`,
        },
        {
          id: "other_catchup",
          label: "Ask about it",
          body: note
            ? `Hey ${first}, saw this: ${update.summary}. Still smiling about ${note}. Catch up soon?`
            : `Hey ${first}, saw this: ${update.summary}. Free to catch up soon?`,
        },
      ];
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
      return !body.includes("been a minute") && o.body.trim().length > 0;
    })
    .slice(0, 2)
    .map((o, i) => ({
      ...o,
      id: o.id || `ai_update_${i + 1}`,
      label: (o.label || updateLabel(update)).trim().slice(0, 40),
    }));

  while (customs.length < 2) {
    const next = tiedFallback[customs.length];
    if (!next) break;
    customs.push(next);
  }

  return [defaultOpt, ...customs].slice(0, 3);
}

export function personalNoteForPrompt(contact: Contact): string | null {
  return personalNote(contact);
}
