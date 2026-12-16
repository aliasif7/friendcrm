/**
 * Template draft smoke tests (no network).
 * Run: npm run test:message-drafts
 */
import assert from "node:assert/strict";
import type { Contact } from "@prisma/client";
import {
  mergeWithBeenAMinute,
  templateLifeUpdateDrafts,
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

const bday = templateLifeUpdateDrafts(contact, {
  updateType: "birthday",
  summary: "Birthday",
});
assert.equal(bday[0].id, "been_a_minute");
assert.ok(bday[1].body.toLowerCase().includes("birthday"));

console.log("messageDrafts.test.ts: ok");
