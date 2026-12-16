/**
 * Template draft smoke tests (no network).
 * Run: npm run test:message-drafts
 */
import assert from "node:assert/strict";
import type { Contact } from "@prisma/client";
import { templateLifeUpdateDrafts } from "./messageDraftTemplates";

const contact = {
  id: "c1",
  userId: "u1",
  name: "Jordan Lee",
  howYouKnowThem: "Old coworker from Acme",
  notes: null,
  email: null,
  phone: null,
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

const drafts = templateLifeUpdateDrafts(contact, {
  updateType: "new_job",
  summary: "Started as PM at Stripe",
  company: "Stripe",
  role: "PM",
});

assert.equal(drafts.length, 3);
for (const d of drafts) {
  assert.ok(d.body.includes("Jordan") || d.body.includes("Stripe"));
  assert.equal(d.body.includes("—"), false);
  assert.equal(d.body.toLowerCase().includes("hope this message finds you"), false);
}

const bday = templateLifeUpdateDrafts(contact, {
  updateType: "birthday",
  summary: "Birthday",
});
assert.ok(bday[0].body.toLowerCase().includes("birthday"));

console.log("messageDrafts.test.ts: ok");
