import { Contact } from "@prisma/client";
import { serializeContact, ContactDto } from "./serialize";
import { namesAreNicknames, nicknameExpanded } from "./shareNicknames";

export type SharePlatform = "linkedin" | "instagram" | "unknown";

export type ShareExtract = {
  personName: string | null;
  updateSummary: string | null;
  linkedinUrl: string | null;
  instagramHandle: string | null;
  platform: SharePlatform;
  confidence: "high" | "medium" | "low";
};

export type ShareMatchReason =
  | "linkedin_url"
  | "instagram_handle"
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
  kind: "linkedin_url" | "instagram_handle" | "name_alias";
  key: string;
};

const LINKEDIN_URL_RE =
  /https?:\/\/(?:www\.)?linkedin\.com\/(?:in|pub|company)\/[^\s"'<>]+/i;

const INSTAGRAM_URL_RE =
  /https?:\/\/(?:www\.)?(?:instagram\.com|instagr\.am)\/([A-Za-z0-9._]+)\/?/i;

const INSTAGRAM_HANDLE_RE = /(?:^|[\s(])@([A-Za-z0-9._]{2,30})\b/;

/** Reserved Instagram path segments that are not user handles. */
const IG_RESERVED = new Set([
  "p",
  "reel",
  "reels",
  "stories",
  "explore",
  "accounts",
  "direct",
  "tv",
  "about",
  "developer",
  "legal",
  "privacy",
  "share",
]);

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

/** Normalize to lowercase handle without @. */
export function normalizeInstagramHandle(raw: string | null | undefined): string | null {
  if (!raw) return null;
  let h = raw.trim();
  if (!h) return null;
  if (h.startsWith("@")) h = h.slice(1);
  // Full URL pasted into the handle field
  const fromUrl = extractInstagramHandle(h);
  if (fromUrl) return fromUrl;
  h = h.toLowerCase().replace(/[^a-z0-9._]/g, "");
  if (h.length < 2 || h.length > 30) return null;
  if (IG_RESERVED.has(h)) return null;
  return h;
}

export function extractInstagramHandle(text: string | null | undefined): string | null {
  if (!text) return null;
  const urlMatch = text.match(INSTAGRAM_URL_RE);
  if (urlMatch?.[1]) {
    const candidate = urlMatch[1].toLowerCase();
    if (!IG_RESERVED.has(candidate)) return candidate;
  }
  const atMatch = text.match(INSTAGRAM_HANDLE_RE);
  if (atMatch?.[1]) {
    const candidate = atMatch[1].toLowerCase();
    if (!IG_RESERVED.has(candidate)) return candidate;
  }
  return null;
}

export function instagramProfileUrl(handle: string): string {
  return `https://www.instagram.com/${normalizeInstagramHandle(handle) ?? handle}/`;
}

/** Canonical source URL for duplicate checks (LI or IG). */
export function normalizeSourceUrl(raw: string): string {
  const trimmed = raw.trim();
  const ig = extractInstagramHandle(trimmed);
  if (ig && /instagram\.com|instagr\.am|@/i.test(trimmed)) {
    return instagramProfileUrl(ig);
  }
  if (/linkedin\.com/i.test(trimmed)) {
    return normalizeLinkedInUrl(trimmed);
  }
  try {
    const u = new URL(trimmed);
    u.hash = "";
    u.search = "";
    return u.toString().replace(/\/+$/, "");
  } catch {
    return trimmed.replace(/\/+$/, "");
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
  if (queryToken.length === 1 && contactToken.startsWith(queryToken)) return true;
  if (queryToken.length >= 2 && contactToken.startsWith(queryToken)) return true;
  if (contactToken.length >= 2 && queryToken.startsWith(contactToken)) return true;
  return false;
}

function firstTokensCompatible(qFirst: string, cFirst: string): boolean {
  if (qFirst === cFirst) return true;
  if (namesAreNicknames(qFirst, cFirst)) return true;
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

  if (qt.length === 1) {
    const qFirst = qt[0]!;
    const cFirst = ct[0]!;
    if (qFirst === cFirst) return { score: 0.93, kind: "exact_name" };
    if (firstTokensCompatible(qFirst, cFirst)) {
      return { score: 0.9, kind: "nickname_name" };
    }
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
    let hits = 0;
    for (const t of qt) {
      if (ct.some((x) => tokensCompatible(t, x))) hits += 1;
    }
    const recall = hits / qt.length;
    const precision = hits / Math.max(ct.length, qt.length);
    const score = Math.max(0, Math.min(1, recall * 0.65 + precision * 0.35));
    return {
      score: score >= 0.55 ? score : 0,
      kind: "fuzzy_name",
    };
  }

  const qLastParts = qt.slice(1);
  const cLastParts = ct.slice(1);

  if (qLastParts.length === 0) {
    return {
      score: namesAreNicknames(qFirst, cFirst) && qFirst !== cFirst ? 0.9 : 0.93,
      kind: qFirst === cFirst ? "exact_name" : "nickname_name",
    };
  }

  if (cLastParts.length === 0) {
    return {
      score: firstOk ? 0.62 : 0,
      kind: qFirst === cFirst ? "exact_name" : "nickname_name",
    };
  }

  let lastHits = 0;
  for (let i = 0; i < qLastParts.length; i++) {
    const qPart = qLastParts[i]!;
    const cPart = cLastParts[Math.min(i, cLastParts.length - 1)]!;
    if (tokensCompatible(qPart, cPart)) lastHits += 1;
    else if (cLastParts.some((x) => tokensCompatible(qPart, x))) lastHits += 1;
  }
  const lastOk = lastHits === qLastParts.length;
  if (!lastOk) {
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
  const exactLast = qLastParts.every(
    (p, i) => p === cLastParts[Math.min(i, cLastParts.length - 1)],
  );
  if (!nickFirst && exactLast && q === c) {
    return { score: 1, kind: "exact_name" };
  }
  if (!nickFirst && exactLast) {
    return { score: 0.98, kind: "exact_name" };
  }
  if (nickFirst && exactLast) {
    return { score: 0.96, kind: "nickname_name" };
  }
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

  if (
    top.reason === "linkedin_url" ||
    top.reason === "instagram_handle" ||
    top.reason === "learned_alias"
  ) {
    return top.score >= 0.99;
  }
  if (top.reason === "exact_name" && top.score >= 0.98) {
    return (
      input.extract.confidence === "high" ||
      Boolean(input.extract.linkedinUrl) ||
      Boolean(input.extract.instagramHandle)
    );
  }
  if (top.reason === "nickname_name" && top.score >= 0.95 && input.extract.confidence === "high") {
    return Boolean(input.extract.linkedinUrl) || Boolean(input.extract.instagramHandle);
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

  const linkedinUrl = extract.linkedinUrl ? normalizeLinkedInUrl(extract.linkedinUrl) : null;
  const igHandle = normalizeInstagramHandle(extract.instagramHandle);

  // 1) Learned LinkedIn map
  if (linkedinUrl) {
    for (const hint of hints) {
      if (hint.kind !== "linkedin_url") continue;
      if (hint.key !== linkedinUrl) continue;
      const c = byId.get(hint.contactId);
      if (c && !c.archivedAt) push(c, 1, "learned_alias");
    }
  }

  // 2) Saved LinkedIn URL on contact
  if (linkedinUrl) {
    for (const c of contacts) {
      if (!c.linkedinUrl) continue;
      if (normalizeLinkedInUrl(c.linkedinUrl) === linkedinUrl) {
        push(c, 1, "linkedin_url");
      }
    }
  }

  // 3) Learned Instagram handle map
  if (igHandle) {
    for (const hint of hints) {
      if (hint.kind !== "instagram_handle") continue;
      if (hint.key !== igHandle) continue;
      const c = byId.get(hint.contactId);
      if (c && !c.archivedAt) push(c, 1, "learned_alias");
    }
  }

  // 4) Saved Instagram handle on contact
  if (igHandle) {
    for (const c of contacts) {
      if (!c.instagramHandle) continue;
      if (normalizeInstagramHandle(c.instagramHandle) === igHandle) {
        push(c, 1, "instagram_handle");
      }
    }
  }

  // 5) Learned name aliases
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

  // 6) Name matching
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

export function detectPlatform(text: string | null | undefined): SharePlatform {
  if (!text) return "unknown";
  if (/linkedin\.com/i.test(text)) return "linkedin";
  if (/instagram\.com|instagr\.am/i.test(text) || INSTAGRAM_HANDLE_RE.test(text)) {
    return "instagram";
  }
  return "unknown";
}

const PLACEHOLDER_SUMMARIES = new Set([
  "life update",
  "photo",
  "a photo",
  "posted a photo",
  "shared a photo",
  "posted photos",
  "shared photos",
  "a picture",
  "posted a picture",
]);

const CAPTION_STOP_WORDS = new Set([
  "they",
  "them",
  "their",
  "went",
  "with",
  "from",
  "have",
  "been",
  "this",
  "that",
  "just",
  "about",
  "photo",
  "update",
  "life",
  "said",
  "says",
]);

function captionBody(text: string | null | undefined): string | null {
  if (!text) return null;
  const cleaned = text
    .replace(LINKEDIN_URL_RE, " ")
    .replace(INSTAGRAM_URL_RE, " ")
    .replace(/\s+/g, " ")
    .trim();
  return cleaned.length >= 4 ? cleaned : null;
}

function isPlaceholderSummary(summary: string | null | undefined): boolean {
  const value = (summary ?? "").trim().toLowerCase();
  return !value || PLACEHOLDER_SUMMARIES.has(value);
}

function captionFacts(text: string): Set<string> {
  return new Set(
    text
      .toLowerCase()
      .split(/[^a-z0-9]+/)
      .filter((word) => word.length >= 4 && !CAPTION_STOP_WORDS.has(word)),
  );
}

/** Keep the user's caption when a photo read drops what they wrote. */
export function preferCaptionSummary(
  caption: string | null | undefined,
  suggested: string | null | undefined,
): string | null {
  const user = captionBody(caption);
  const model = suggested?.trim() || null;
  if (!user) return model;
  if (isPlaceholderSummary(model)) return user;
  const facts = captionFacts(user);
  if (facts.size === 0) return model;
  const haystack = model!.toLowerCase();
  for (const fact of facts) {
    if (haystack.includes(fact)) return model;
  }
  return user;
}

export function heuristicExtract(text: string | null | undefined): ShareExtract {
  const linkedinUrl = extractLinkedInUrl(text);
  const instagramHandle = extractInstagramHandle(text);
  let platform = detectPlatform(text);
  if (linkedinUrl) platform = "linkedin";
  else if (instagramHandle) platform = "instagram";

  let personName: string | null = null;
  let updateSummary: string | null = null;

  if (text) {
    const shared = text.match(
      /^([A-Z][A-Za-z.'\-]+(?:\s+[A-Z][A-Za-z.'\-]+){0,3})\s+shared\b/m,
    );
    const possessive = text.match(
      /^([A-Z][A-Za-z.'\-]+(?:\s+[A-Z][A-Za-z.'\-]+){0,3})'s\s+(?:post|update|reel)\b/im,
    );
    // Instagram often shows "@handle" or "Name (@handle)"
    const igDisplay = text.match(
      /^([A-Z][A-Za-z.'\-]+(?:\s+[A-Z][A-Za-z.'\-]+){0,3})\s*\(@[A-Za-z0-9._]+\)/m,
    );
    personName =
      shared?.[1]?.trim() ??
      possessive?.[1]?.trim() ??
      igDisplay?.[1]?.trim() ??
      null;

    const cleaned = text
      .replace(LINKEDIN_URL_RE, "")
      .replace(INSTAGRAM_URL_RE, "")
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
    instagramHandle,
    platform,
    confidence: linkedinUrl || instagramHandle || personName ? "medium" : "low",
  };
}

export function normalizeSummaryKey(summary: string): string {
  return summary
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9\s]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}
