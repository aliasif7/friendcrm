import { Contact } from "@prisma/client";
import { serializeContact, ContactDto } from "./serialize";
import { namesAreNicknames, nicknameExpanded } from "./shareNicknames";

export type ShareExtract = {
  personName: string | null;
  updateSummary: string | null;
  linkedinUrl: string | null;
  confidence: "high" | "medium" | "low";
};

export type ShareMatchReason =
  | "linkedin_url"
  | "learned_alias"
  | "exact_name"
  | "nickname_name"
  | "fuzzy_name";

export type ShareMatch = {
  contact: ContactDto;
  score: number;
  reason: ShareMatchReason;
};

export type ShareIdentityHint = {
  contactId: string;
  kind: "linkedin_url" | "name_alias";
  key: string;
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

export function normalizeName(name: string): string {
  return name
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9\s]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

export function normalizeAliasKey(name: string): string {
  return normalizeName(name);
}

function nameTokens(name: string): string[] {
  return normalizeName(name).split(" ").filter((t) => t.length >= 1);
}

function tokensCompatible(queryToken: string, contactToken: string): boolean {
  if (queryToken === contactToken) return true;
  if (namesAreNicknames(queryToken, contactToken)) return true;
  // Incomplete / initial last names: "S" → "Smith", "Smi" → "Smith"
  if (queryToken.length === 1 && contactToken.startsWith(queryToken)) return true;
  if (queryToken.length >= 2 && contactToken.startsWith(queryToken)) return true;
  if (contactToken.length >= 2 && queryToken.startsWith(contactToken)) return true;
  return false;
}

function firstTokensCompatible(qFirst: string, cFirst: string): boolean {
  if (qFirst === cFirst) return true;
  if (namesAreNicknames(qFirst, cFirst)) return true;
  // Rare: shared nickname set overlap via expansion
  const qSet = nicknameExpanded(qFirst);
  for (const t of nicknameExpanded(cFirst)) {
    if (qSet.has(t)) return true;
  }
  return false;
}

export type NameMatchDetail = {
  score: number;
  kind: "exact_name" | "nickname_name" | "fuzzy_name";
};

/**
 * Score 0..1 how well query matches contact name.
 * Handles nicknames (Mike↔Michael) and incomplete last names (Mike S → Michael Smith).
 */
export function nameMatchScore(query: string, contactName: string): number {
  return nameMatchDetail(query, contactName).score;
}

export function nameMatchDetail(query: string, contactName: string): NameMatchDetail {
  const q = normalizeName(query);
  const c = normalizeName(contactName);
  if (!q || !c) return { score: 0, kind: "fuzzy_name" };
  if (q === c) return { score: 1, kind: "exact_name" };

  const qt = nameTokens(query);
  const ct = nameTokens(contactName);
  if (qt.length === 0 || ct.length === 0) return { score: 0, kind: "fuzzy_name" };

  // Single-token query: first-name only ("Mike" → "Michael Smith")
  if (qt.length === 1) {
    const qFirst = qt[0]!;
    const cFirst = ct[0]!;
    if (qFirst === cFirst) return { score: 0.93, kind: "exact_name" };
    if (firstTokensCompatible(qFirst, cFirst)) {
      return { score: 0.9, kind: "nickname_name" };
    }
    // Also allow matching a middle/last token exactly (unusual but safe)
    if (ct.some((t) => t === qFirst)) return { score: 0.72, kind: "fuzzy_name" };
    if (ct.some((t) => namesAreNicknames(qFirst, t))) {
      return { score: 0.7, kind: "nickname_name" };
    }
    return { score: 0, kind: "fuzzy_name" };
  }

  const qFirst = qt[0]!;
  const cFirst = ct[0]!;
  const firstOk = firstTokensCompatible(qFirst, cFirst);
  if (!firstOk) {
    // Fall back to bag-of-tokens fuzzy (no first-name lock)
    let hits = 0;
    for (const t of qt) {
      if (ct.some((x) => tokensCompatible(t, x))) hits += 1;
    }
    const recall = hits / qt.length;
    const precision = hits / Math.max(ct.length, qt.length);
    const score = Math.max(0, Math.min(1, recall * 0.65 + precision * 0.35));
    return {
      score: score >= 0.55 ? score : 0,
      kind: score >= 0.85 ? "fuzzy_name" : "fuzzy_name",
    };
  }

  const qLastParts = qt.slice(1);
  const cLastParts = ct.slice(1);

  // First matches; no last name on query ("Mike" already handled). With last(s):
  if (qLastParts.length === 0) {
    return {
      score: namesAreNicknames(qFirst, cFirst) && qFirst !== cFirst ? 0.9 : 0.93,
      kind: qFirst === cFirst ? "exact_name" : "nickname_name",
    };
  }

  if (cLastParts.length === 0) {
    // Contact only has one name; query has more — weak
    return {
      score: firstOk ? 0.62 : 0,
      kind: qFirst === cFirst ? "exact_name" : "nickname_name",
    };
  }

  // Compare last-name tokens in order (supports incomplete last)
  let lastHits = 0;
  for (let i = 0; i < qLastParts.length; i++) {
    const qPart = qLastParts[i]!;
    const cPart = cLastParts[Math.min(i, cLastParts.length - 1)]!;
    if (tokensCompatible(qPart, cPart)) lastHits += 1;
    else if (cLastParts.some((x) => tokensCompatible(qPart, x))) lastHits += 1;
  }
  const lastOk = lastHits === qLastParts.length;
  if (!lastOk) {
    // Partial: some last tokens matched
    const partial = lastHits / qLastParts.length;
    if (partial >= 0.5) {
      return {
        score: 0.7 + partial * 0.1,
        kind: qFirst === cFirst ? "fuzzy_name" : "nickname_name",
      };
    }
    return { score: 0, kind: "fuzzy_name" };
  }

  const nickFirst = qFirst !== cFirst && namesAreNicknames(qFirst, cFirst);
  const exactLast = qLastParts.every((p, i) => p === cLastParts[Math.min(i, cLastParts.length - 1)]);
  if (!nickFirst && exactLast && q === c) {
    return { score: 1, kind: "exact_name" };
  }
  if (!nickFirst && exactLast) {
    return { score: 0.98, kind: "exact_name" };
  }
  if (nickFirst && exactLast) {
    return { score: 0.96, kind: "nickname_name" };
  }
  // Incomplete last ("mike s" / "mike smi")
  return {
    score: nickFirst ? 0.92 : 0.94,
    kind: nickFirst ? "nickname_name" : "exact_name",
  };
}

export function shouldAutoSave(input: {
  extract: ShareExtract;
  matches: ShareMatch[];
}): boolean {
  const top = input.matches[0];
  if (!top) return false;
  if (!input.extract.updateSummary?.trim() && !input.extract.personName) return false;

  if (top.reason === "linkedin_url" || top.reason === "learned_alias") {
    return top.score >= 0.99;
  }
  if (top.reason === "exact_name" && top.score >= 0.98) {
    return input.extract.confidence === "high" || Boolean(input.extract.linkedinUrl);
  }
  if (top.reason === "nickname_name" && top.score >= 0.95 && input.extract.confidence === "high") {
    return Boolean(input.extract.linkedinUrl);
  }
  return false;
}

export function matchContacts(
  contacts: Contact[],
  extract: ShareExtract,
  hints: ShareIdentityHint[] = [],
  now = new Date(),
): ShareMatch[] {
  const byId = new Map(contacts.map((c) => [c.id, c]));
  const out: ShareMatch[] = [];
  const seen = new Set<string>();

  const push = (contact: Contact, score: number, reason: ShareMatchReason) => {
    if (seen.has(contact.id)) return;
    seen.add(contact.id);
    out.push({ contact: serializeContact(contact, now), score, reason });
  };

  const url = extract.linkedinUrl ? normalizeLinkedInUrl(extract.linkedinUrl) : null;

  // 1) Learned LinkedIn map
  if (url) {
    for (const hint of hints) {
      if (hint.kind !== "linkedin_url") continue;
      if (hint.key !== url) continue;
      const c = byId.get(hint.contactId);
      if (c && !c.archivedAt) push(c, 1, "learned_alias");
    }
  }

  // 2) Saved profile URL on contact
  if (url) {
    for (const c of contacts) {
      if (!c.linkedinUrl) continue;
      if (normalizeLinkedInUrl(c.linkedinUrl) === url) {
        push(c, 1, "linkedin_url");
      }
    }
  }

  // 3) Learned name aliases
  const name = extract.personName?.trim();
  const aliasKey = name ? normalizeAliasKey(name) : null;
  if (aliasKey) {
    for (const hint of hints) {
      if (hint.kind !== "name_alias") continue;
      if (hint.key !== aliasKey) continue;
      const c = byId.get(hint.contactId);
      if (c && !c.archivedAt) push(c, 0.99, "learned_alias");
    }
  }

  // 4) Name matching (nicknames + incomplete last names)
  if (name) {
    for (const c of contacts) {
      if (c.archivedAt) continue;
      if (seen.has(c.id)) continue;
      const detail = nameMatchDetail(name, c.name);
      if (detail.score < 0.55) continue;
      push(c, detail.score, detail.kind);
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

/** Normalize summary text for duplicate comparison. */
export function normalizeSummaryKey(summary: string): string {
  return summary
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9\s]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}
