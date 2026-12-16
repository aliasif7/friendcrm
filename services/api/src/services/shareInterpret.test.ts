/**
 * Share interpret matching / URL helpers (no network).
 * Run: npm run test:share-interpret
 */
import assert from "node:assert/strict";
import type { Contact } from "@prisma/client";
import {
  extractLinkedInUrl,
  matchContacts,
  nameMatchDetail,
  nameMatchScore,
  normalizeLinkedInUrl,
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

assert.equal(nameMatchScore("Jane Doe", "Jane Doe"), 1);
assert.ok(nameMatchScore("Jane", "Jane Doe") >= 0.9);
assert.ok(nameMatchScore("jane doe", "Jane A. Doe") >= 0.55);
assert.ok(nameMatchScore("Totally Different", "Jane Doe") < 0.55);

// Nicknames: Mike ↔ Michael
assert.equal(namesAreNicknames("mike", "michael"), true);
assert.ok(nameMatchDetail("Mike Smith", "Michael Smith").score >= 0.95);
assert.equal(nameMatchDetail("Mike Smith", "Michael Smith").kind, "nickname_name");
assert.ok(nameMatchDetail("Mike", "Michael Smith").score >= 0.88);

// Incomplete / initial last names
assert.ok(nameMatchDetail("Mike S", "Michael Smith").score >= 0.9);
assert.ok(nameMatchDetail("Michael Smi", "Michael Smith").score >= 0.9);
assert.ok(nameMatchDetail("Mike Sm", "Michael Jones").score < 0.55);

const people = [
  contact({ id: "1", name: "Jordan Lee", linkedinUrl: "https://www.linkedin.com/in/jordan-lee" }),
  contact({ id: "2", name: "Sam Rivera" }),
  contact({ id: "3", name: "Alex Kim", archivedAt: new Date() }),
  contact({ id: "4", name: "Michael Smith" }),
];

const byUrl: ShareExtract = {
  personName: null,
  updateSummary: "Started at Stripe",
  linkedinUrl: "https://linkedin.com/in/jordan-lee/",
  confidence: "high",
};
const urlMatches = matchContacts(people, byUrl);
assert.equal(urlMatches.length, 1);
assert.equal(urlMatches[0].contact.id, "1");
assert.equal(urlMatches[0].reason, "linkedin_url");
assert.equal(shouldAutoSave({ extract: byUrl, matches: urlMatches }), true);

const byName: ShareExtract = {
  personName: "Sam Rivera",
  updateSummary: "Promoted to director",
  linkedinUrl: null,
  confidence: "medium",
};
const nameMatches = matchContacts(people, byName);
assert.equal(nameMatches[0].contact.id, "2");
assert.equal(nameMatches[0].reason, "exact_name");

// Nickname match
const byNick: ShareExtract = {
  personName: "Mike Smith",
  updateSummary: "New role at Acme",
  linkedinUrl: null,
  confidence: "high",
};
const nickMatches = matchContacts(people, byNick);
assert.equal(nickMatches[0].contact.id, "4");
assert.equal(nickMatches[0].reason, "nickname_name");

// Learned alias beats fuzzy name
const learned = matchContacts(
  people,
  {
    personName: "Mikey",
    updateSummary: "Congrats",
    linkedinUrl: null,
    confidence: "medium",
  },
  [{ contactId: "4", kind: "name_alias", key: "mikey" }],
);
assert.equal(learned[0].contact.id, "4");
assert.equal(learned[0].reason, "learned_alias");
assert.equal(
  shouldAutoSave({
    extract: {
      personName: "Mikey",
      updateSummary: "Congrats",
      linkedinUrl: null,
      confidence: "medium",
    },
    matches: learned,
  }),
  true,
);

// Archived contacts are skipped for name match.
const archived: ShareExtract = {
  personName: "Alex Kim",
  updateSummary: "Hello",
  linkedinUrl: null,
  confidence: "low",
};
assert.equal(matchContacts(people, archived).length, 0);

console.log("shareInterpret.test.ts: ok");
