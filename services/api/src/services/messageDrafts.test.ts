/**
 * Template draft smoke tests (no network).
 * Run: npm run test:message-drafts
 */
import assert from "node:assert/strict";
import type { Contact } from "@prisma/client";
import {
  buildMessageDraftPrompt,
  buildReachOutDraftPrompt,
  draftLooksUnnatural,
  draftMentionsPrivateContext,
  mergeWithBeenAMinute,
  personalNoteForPrompt,
  spokenUpdateMention,
  templateLifeUpdateDrafts,
  templateReachOutDrafts,
} from "./messageDraftTemplates";

const contact = {
  id: "c1",
  userId: "u1",
  name: "Jordan Lee",
  howYouKnowThem: "Old coworker from Acme",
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
} as Contact;

const update = {
  updateType: "new_job" as const,
  summary: "Started as PM at Stripe",
  company: "Stripe",
  role: "PM",
};

const drafts = templateLifeUpdateDrafts(contact, update);
assert.equal(drafts.length, 3);
assert.equal(drafts[0].id, "been_a_minute");
assert.match(drafts[0].body.toLowerCase(), /been a minute/);
assert.ok(drafts[1].body.includes("Stripe") || drafts[1].body.includes("PM"));
assert.ok(drafts[2].body.includes("Stripe") || drafts[2].body.includes("PM"));
for (const d of drafts) {
  assert.equal(d.body.includes("—"), false);
}

const merged = mergeWithBeenAMinute(contact, update, [
  {
    id: "ai1",
    label: "About Stripe",
    body: "Hey Jordan! Just saw the PM role at Stripe. Congrats!",
  },
]);
assert.equal(merged[0].id, "been_a_minute");
assert.equal(merged.length, 3);
assert.ok(merged[1].body.includes("Stripe"));

const yosemiteDrafts = templateLifeUpdateDrafts(
  { ...contact, name: "Zako Abraham" } as Contact,
  { updateType: "travel", summary: "Went to Yosemite" },
);
assert.match(yosemiteDrafts[1].body.toLowerCase(), /yosemite/);
assert.match(yosemiteDrafts[2].body.toLowerCase(), /yosemite/);
assert.equal(yosemiteDrafts[1].body.toLowerCase().includes("your life update"), false);

const bday = templateLifeUpdateDrafts(contact, {
  updateType: "birthday",
  summary: "Birthday",
});
assert.equal(bday[0].id, "been_a_minute");
assert.ok(bday[1].body.toLowerCase().includes("birthday"));

const otherContact = {
  ...contact,
  name: "Aeshnah",
  howYouKnowThem: "hinge",
} as Contact;
const nailUpdate = {
  updateType: "other" as const,
  summary: "Broke her nail and then fixed it",
};
assert.equal(
  spokenUpdateMention(nailUpdate.summary),
  "you broke your nail and then fixed it",
);
const otherDrafts = templateLifeUpdateDrafts(otherContact, nailUpdate);
assert.equal(otherDrafts[1].label, "Your update");
assert.equal(otherDrafts[2].label, "Ask about it");
assert.equal(
  otherDrafts[1].body,
  "Hey Aeshnah! I saw you broke your nail and then fixed it. Would love to hear more.",
);
assert.equal(
  otherDrafts[2].body,
  "Hey Aeshnah, I saw you broke your nail and then fixed it. Free to catch up soon?",
);
for (const d of otherDrafts) {
  assert.equal(d.body.includes("("), false);
  assert.equal(d.body.toLowerCase().includes("saw this:"), false);
  assert.equal(d.label.includes("…"), false);
}

assert.equal(
  draftLooksUnnatural(
    "Hey Aeshnah! Just saw your update (Broke her nail and then fixed it). Would love to hear more.",
    nailUpdate.summary,
  ),
  true,
);
assert.equal(
  draftLooksUnnatural(
    "Hey Aeshnah, saw this: Broke her nail and then fixed it. Catch up soon?",
    nailUpdate.summary,
  ),
  true,
);

const replaced = mergeWithBeenAMinute(otherContact, nailUpdate, [
  {
    id: "ai1",
    label: "Broke her nail and then fix…",
    body: "Hey Aeshnah! Just saw your update (Broke her nail and then fixed it). Would love to hear more.",
  },
  {
    id: "ai2",
    label: "Ask about it",
    body: "Hey Aeshnah, saw this: Broke her nail and then fixed it. Catch up soon?",
  },
]);
assert.equal(replaced[1].body.includes("("), false);
assert.equal(replaced[2].body.toLowerCase().includes("saw this:"), false);
assert.equal(replaced[1].label.includes("…"), false);

const prompt = buildMessageDraftPrompt(otherContact, nailUpdate);
assert.match(prompt, /ordinary spoken sentences/i);
assert.match(prompt, /NEVER paste the raw update in parentheses/);
assert.match(prompt, /saw this:/);
assert.match(prompt, /second person/);
assert.match(prompt, /from your phone/);

const phoneContact = {
  ...contact,
  name: "Zahra Rehman",
  howYouKnowThem: "From your phone",
  notes: null,
  lastContactedAt: null,
} as Contact;
assert.equal(personalNoteForPrompt(phoneContact), null);
const phoneDrafts = templateReachOutDrafts(phoneContact);
assert.equal(phoneDrafts.length, 3);
for (const draft of phoneDrafts) {
  assert.equal(draft.body.toLowerCase().includes("from your phone"), false);
  assert.equal(draft.body.toLowerCase().includes("still smiling"), false);
}
assert.equal(
  draftMentionsPrivateContext(
    "Hey Zahra! Still smiling about From your phone. Want to catch up soon?",
    phoneContact,
  ),
  true,
);
const reachPrompt = buildReachOutDraftPrompt(phoneContact);
assert.match(reachPrompt, /How they know them: \(none\)/);
assert.equal(reachPrompt.includes("How they know them: From your phone"), false);

console.log("messageDrafts.test.ts: ok");
