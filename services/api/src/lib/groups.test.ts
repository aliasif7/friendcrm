import assert from "node:assert/strict";
import { computeNextDueAt, computeWarmth, homeBucket } from "./cadence";

/**
 * Groups reuse contact cadence helpers with lastMessagedAt as lastContactedAt.
 * This locks that mapping so a group reminder behaves like a contact reach-out.
 */
function run() {
  const now = new Date("2026-12-15T18:00:00.000Z");

  const dueImmediately = computeNextDueAt({
    cadenceDays: 30,
    lastContactedAt: null,
    timezone: "America/New_York",
    now,
  });
  assert.equal(dueImmediately?.toISOString(), now.toISOString());

  assert.equal(
    homeBucket({
      cadenceDays: 14,
      lastContactedAt: null,
      nextDueAt: now,
      archivedAt: null,
      now,
    }),
    "overdue",
  );

  assert.equal(
    computeWarmth({
      cadenceDays: 14,
      lastContactedAt: null,
      nextDueAt: now,
      archivedAt: null,
      now,
    }),
    "never",
  );

  const lastMessaged = new Date("2026-12-01T12:00:00.000Z");
  const next = computeNextDueAt({
    cadenceDays: 14,
    lastContactedAt: lastMessaged,
    timezone: "UTC",
    now,
  });
  assert.ok(next);
  assert.equal(
    homeBucket({
      cadenceDays: 14,
      lastContactedAt: lastMessaged,
      nextDueAt: next!,
      archivedAt: null,
      now,
    }),
    "due",
  );

  console.log("groups.test.ts: ok");
}

run();
