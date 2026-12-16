import { Contact } from "@prisma/client";
import { serializeContact, ContactDto } from "./serialize";

export type ShareExtract = {
  personName: string | null;
  updateSummary: string | null;
  linkedinUrl: string | null;
  confidence: "high" | "medium" | "low";
};

export type ShareMatch = {
  contact: ContactDto;
  score: number;
  reason: "linkedin_url" | "exact_name" | "fuzzy_name";
};

const LINKEDIN_URL_RE =
  /https?:\/\/(?:www\.)?linkedin\.com\/(?:in|pub|company)\/[^\s"'<>]+/i;

export function extractLinkedInUrl(text: string | null | undefined): string | null {
  if (!text) return null;
  const m = text.match(LINKEDIN_URL_RE);
  if (!m) return null;
  return normalizeLinkedInUrl(m[0]);
}

/** Strip tracking junk; keep canonical /in/... path. */
export function normalizeLinkedInUrl(raw: string): string {
  try {
    const u = new URL(raw.trim());
    u.hash = "";
    u.search = "";
    const path = u.pathname.replace(/\/+$/, "");
    return `https://www.linkedin.com${path}`;
  } catch {
    return raw.trim().replace(/\/+$/, "");
  }
}

function normalizeName(name: string): string {
  return name
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9\s]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

function nameTokens(name: string): string[] {
  return normalizeName(name).split(" ").filter((t) => t.length > 1);
}

/** Score 0..1 how well query matches contact name. */
export function nameMatchScore(query: string, contactName: string): number {
  const q = normalizeName(query);
  const c = normalizeName(contactName);
  if (!q || !c) return 0;
  if (q === c) return 1;
  if (c.includes(q) || q.includes(c)) return 0.92;

  const qt = nameTokens(query);
  const ct = nameTokens(contactName);
  if (qt.length === 0 || ct.length === 0) return 0;

  let hits = 0;
  for (const t of qt) {
    if (ct.some((x) => x === t || x.startsWith(t) || t.startsWith(x))) hits += 1;
  }
  const recall = hits / qt.length;
  const precision = hits / Math.max(ct.length, qt.length);
  return Math.max(0, Math.min(1, recall * 0.65 + precision * 0.35));
}

export function matchContacts(
  contacts: Contact[],
  extract: ShareExtract,
  now = new Date(),
): ShareMatch[] {
  const out: ShareMatch[] = [];
  const url = extract.linkedinUrl ? normalizeLinkedInUrl(extract.linkedinUrl) : null;

  if (url) {
    for (const c of contacts) {
      if (!c.linkedinUrl) continue;
      if (normalizeLinkedInUrl(c.linkedinUrl) === url) {
        out.push({
          contact: serializeContact(c, now),
          score: 1,
          reason: "linkedin_url",
        });
      }
    }
  }

  const name = extract.personName?.trim();
  if (name) {
    for (const c of contacts) {
      if (c.archivedAt) continue;
      if (out.some((m) => m.contact.id === c.id)) continue;
      const score = nameMatchScore(name, c.name);
      if (score < 0.55) continue;
      out.push({
        contact: serializeContact(c, now),
        score,
        reason: score >= 0.99 ? "exact_name" : "fuzzy_name",
      });
    }
  }

  out.sort((a, b) => b.score - a.score);
  return out.slice(0, 8);
}

export function heuristicExtract(text: string | null | undefined): ShareExtract {
  const linkedinUrl = extractLinkedInUrl(text);
  let personName: string | null = null;
  let updateSummary: string | null = null;

  if (text) {
    const shared = text.match(
      /^([A-Z][A-Za-z.'\-]+(?:\s+[A-Z][A-Za-z.'\-]+){0,3})\s+shared\b/m,
    );
    const possessive = text.match(
      /^([A-Z][A-Za-z.'\-]+(?:\s+[A-Z][A-Za-z.'\-]+){0,3})'s\s+(?:post|update)\b/im,
    );
    personName = shared?.[1]?.trim() ?? possessive?.[1]?.trim() ?? null;

    const cleaned = text
      .replace(LINKEDIN_URL_RE, "")
      .replace(/\s+/g, " ")
      .trim();
    if (cleaned.length >= 12) {
      updateSummary = cleaned.slice(0, 280);
    }
  }

  return {
    personName,
    updateSummary,
    linkedinUrl,
    confidence: linkedinUrl || personName ? "medium" : "low",
  };
}
