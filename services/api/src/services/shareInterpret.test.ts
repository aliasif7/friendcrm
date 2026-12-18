/**
 * Share interpret matching / URL helpers (no network).
 * Run: npm run test:share-interpret
 */
import assert from "node:assert/strict";
import type { Contact } from "@prisma/client";
import {
  extractInstagramHandle,
  extractLinkedInUrl,
  matchContacts,
  nameMatchDetail,
  nameMatchScore,
  normalizeInstagramHandle,
  normalizeLinkedInUrl,
  preferCaptionSummary,
  shouldAutoSave,
  type ShareExtract,
} from "./shareInterpretCore";
import { namesAreNicknames } from "./shareNicknames";

function contact(partial: Partial<Contact> & { id: string; name: string }): Contact {
  return {
    userId: "u1",
    howYouKnowThem: null,
    notes: null,
    email: null,
    phone: null,
    linkedinUrl: null,
    instagramHandle: null,
    preferredChannel: null,
    cadenceDays: 30,
    lastContactedAt: null,
    nextDueAt: null,
    archivedAt: null,
    mutedUntil: null,
    photoData: null,
    createdAt: new Date(),
    updatedAt: new Date(),
    ...partial,
  } as Contact;
}

assert.equal(
  normalizeLinkedInUrl("https://www.linkedin.com/in/jane-doe/?utm_source=share"),
  "https://www.linkedin.com/in/jane-doe",
);

assert.equal(
  extractLinkedInUrl("Saw this https://linkedin.com/in/alex-kim/ and more"),
  "https://www.linkedin.com/in/alex-kim",
);

assert.equal(normalizeInstagramHandle("@Jordan.Lee"), "jordan.lee");
assert.equal(
  extractInstagramHandle("Check https://www.instagram.com/jordan.lee/reel/xyz"),
  "jordan.lee",
);
assert.equal(extractInstagramHandle("instagram.com/p/abc123"), null);
assert.equal(extractInstagramHandle("hi @sam_rivera cool"), "sam_rivera");

assert.equal(nameMatchScore("Jane Doe", "Jane Doe"), 1);
assert.ok(nameMatchScore("Jane", "Jane Doe") >= 0.9);
assert.ok(nameMatchScore("jane doe", "Jane A. Doe") >= 0.55);
assert.ok(nameMatchScore("Totally Different", "Jane Doe") < 0.55);

assert.equal(namesAreNicknames("mike", "michael"), true);
assert.ok(nameMatchDetail("Mike Smith", "Michael Smith").score >= 0.95);

const people = [
  contact({ id: "1", name: "Jordan Lee", linkedinUrl: "https://www.linkedin.com/in/jordan-lee" }),
  contact({ id: "2", name: "Sam Rivera", instagramHandle: "sam_rivera" }),
  contact({ id: "3", name: "Alex Kim", archivedAt: new Date() }),
  contact({ id: "4", name: "Michael Smith" }),
];

const byUrl: ShareExtract = {
  personName: null,
  updateSummary: "Started at Stripe",
  linkedinUrl: "https://linkedin.com/in/jordan-lee/",
  instagramHandle: null,
  platform: "linkedin",
  confidence: "high",
};
const urlMatches = matchContacts(people, byUrl);
assert.equal(urlMatches[0].contact.id, "1");
assert.equal(urlMatches[0].reason, "linkedin_url");
assert.equal(shouldAutoSave({ extract: byUrl, matches: urlMatches }), true);

const byIg: ShareExtract = {
  personName: null,
  updateSummary: "New reel about the trip",
  linkedinUrl: null,
  instagramHandle: "sam_rivera",
  platform: "instagram",
  confidence: "high",
};
const igMatches = matchContacts(people, byIg);
assert.equal(igMatches[0].contact.id, "2");
assert.equal(igMatches[0].reason, "instagram_handle");
assert.equal(shouldAutoSave({ extract: byIg, matches: igMatches }), true);

const learnedIg = matchContacts(
  people,
  {
    personName: null,
    updateSummary: "Story",
    linkedinUrl: null,
    instagramHandle: "sam_rivera",
    platform: "instagram",
    confidence: "medium",
  },
  [{ contactId: "2", kind: "instagram_handle", key: "sam_rivera" }],
);
assert.equal(learnedIg[0].reason, "learned_alias");

const byNick: ShareExtract = {
  personName: "Mike Smith",
  updateSummary: "New role at Acme",
  linkedinUrl: null,
  instagramHandle: null,
  platform: "unknown",
  confidence: "high",
};
const nickMatches = matchContacts(people, byNick);
assert.equal(nickMatches[0].contact.id, "4");
assert.equal(nickMatches[0].reason, "nickname_name");

assert.equal(
  matchContacts(people, {
    personName: "Alex Kim",
    updateSummary: "Hello",
    linkedinUrl: null,
    instagramHandle: null,
    platform: "unknown",
    confidence: "low",
  }).length,
  0,
);

assert.equal(
  preferCaptionSummary("they went to yosemite", "Life update"),
  "they went to yosemite",
);
assert.equal(
  preferCaptionSummary("they went to yosemite", "Went camping"),
  "they went to yosemite",
);
assert.equal(
  preferCaptionSummary("they went to yosemite", "Went camping in Yosemite"),
  "Went camping in Yosemite",
);

console.log("shareInterpret.test.ts: ok");
