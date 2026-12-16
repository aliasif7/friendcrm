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

/** Deterministic fallback used when no AI key is set or the model fails. */
export function templateLifeUpdateDrafts(
  contact: Contact,
  update: LifeUpdateDraftInput,
): MessageDraftOption[] {
  const first = firstNameOf(contact.name);
  const note = personalNote(contact);
  const company = update.company?.trim() || null;
  const role = update.role?.trim() || null;
  const years = update.years ?? null;

  switch (update.updateType) {
    case "birthday":
      return [
        {
          id: "bday_warm",
          label: "Birthday",
          body: note
            ? `Happy birthday ${first}! Hope you're doing something fun today. Miss our ${note} energy.`
            : `Happy birthday ${first}! Hope you're doing something fun today. We're overdue for a catch-up.`,
        },
        {
          id: "bday_short",
          label: "Short hello",
          body: `Happy birthday ${first}! Hope it's a great one.`,
        },
        {
          id: "bday_catchup",
          label: "Catch up",
          body: `Happy birthday ${first}! Would love to catch up soon if you're free.`,
        },
      ];
    case "anniversary": {
      const yearsBit = years == null ? "the anniversary" : `${years} years`;
      const atBit = company ? ` at ${company}` : "";
      return [
        {
          id: "anniv_congrats",
          label: "Congrats",
          body: `Hey ${first}, ${yearsBit}${atBit}, that's awesome. Hope you're still loving it. What's been the best part lately?`,
        },
        {
          id: "anniv_short",
          label: "Short hello",
          body: `Congrats on ${yearsBit}${atBit}, ${first}! Really cool to see.`,
        },
        {
          id: "anniv_catchup",
          label: "Catch up",
          body: note
            ? `Hey ${first}, saw the work anniversary news. Still think about ${note}. Coffee soon?`
            : `Hey ${first}, saw the work anniversary news. Coffee soon to celebrate?`,
        },
      ];
    }
    case "promotion": {
      const roleBit = role || "the new role";
      const atBit = company ? ` at ${company}` : "";
      return [
        {
          id: "promo_congrats",
          label: "Congrats",
          body: note
            ? `Hey ${first}, congrats on ${roleBit}${atBit}! Well deserved. You were great at ${note}. Coffee soon?`
            : `Hey ${first}, congrats on ${roleBit}${atBit}! Well deserved. Coffee soon?`,
        },
        {
          id: "promo_short",
          label: "Short hello",
          body: `Congrats on ${roleBit}${atBit}, ${first}! So happy for you.`,
        },
        {
          id: "promo_proud",
          label: "Proud of you",
          body: `Just saw the news, ${first}. Congrats on ${roleBit}${atBit}. Proud of you.`,
        },
      ];
    }
    case "new_job": {
      const atBit = company || "the new gig";
      const detail = role ? `${role} at ${atBit}` : atBit;
      return [
        {
          id: "job_congrats",
          label: "Congrats",
          body: note
            ? `Hey ${first}! Just saw you're at ${detail} now, huge congrats. Still into ${note}? Would love to hear how it's going.`
            : `Hey ${first}! Just saw you're at ${detail} now, huge congrats. Would love to hear how it's going.`,
        },
        {
          id: "job_short",
          label: "Short hello",
          body: `Congrats on the new role at ${atBit}, ${first}! Exciting news.`,
        },
        {
          id: "job_catchup",
          label: "Catch up",
          body: `Hey ${first}, saw the ${detail} news. Want to catch up soon and tell me about it?`,
        },
      ];
    }
    default:
      return [
        {
          id: "other_saw",
          label: "Saw the news",
          body: `Hey ${first}! Just saw: ${update.summary}. Congrats, would love to hear more.`,
        },
        {
          id: "other_short",
          label: "Short hello",
          body: `Hey ${first}, saw your update. Congrats!`,
        },
        {
          id: "other_catchup",
          label: "Catch up",
          body: note
            ? `Hey ${first}, saw your latest update. Still smiling about ${note}. Catch up soon?`
            : `Hey ${first}, saw your latest update. Free to catch up soon?`,
        },
      ];
  }
}

export function personalNoteForPrompt(contact: Contact): string | null {
  return personalNote(contact);
}
