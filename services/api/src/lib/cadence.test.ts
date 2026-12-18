import assert from "node:assert/strict";
import {
  CADENCE_PRESETS,
  computeNextDueAt,
  computeWarmth,
  homeBucket,
} from "./cadence";

function run() {
  const now = new Date("2026-12-07T15:00:00.000Z");

  assert.equal(CADENCE_PRESETS.weekly, 7);
  assert.equal(CADENCE_PRESETS.biweekly, 14);
  assert.equal(CADENCE_PRESETS.monthly, 30);
  assert.equal(CADENCE_PRESETS.quarterly, 90);
  assert.equal(CADENCE_PRESETS.semiannual, 180);

  const dueNow = computeNextDueAt({
    cadenceDays: 30,
    lastContactedAt: null,
    timezone: "America/New_York",
    now,
  });
  assert.equal(dueNow?.toISOString(), now.toISOString());

  // Never contacted + due now → Home overdue; warmth stays "never" (not a Home label)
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

  // Snooze (PRD §8.4): future nextDueAt, lastContactedAt unchanged → leave reach-out
  const snoozedUntil = new Date(now.getTime() + 3 * 86_400_000);
  assert.equal(
    homeBucket({
      cadenceDays: 14,
      lastContactedAt: null,
      nextDueAt: snoozedUntil,
      archivedAt: null,
      now,
    }),
    "upcoming",
  );
  assert.equal(
    computeWarmth({
      cadenceDays: 14,
      lastContactedAt: null,
      nextDueAt: snoozedUntil,
      archivedAt: null,
      now,
    }),
    "warm",
  );
  const snoozedFar = new Date(now.getTime() + 10 * 86_400_000);
  assert.equal(
    homeBucket({
      cadenceDays: 30,
      lastContactedAt: null,
      nextDueAt: snoozedFar,
      archivedAt: null,
      now,
    }),
    "ok",
  );
  // Already-messaged contact snoozed the same way
  assert.equal(
    homeBucket({
      cadenceDays: 30,
      lastContactedAt: new Date(now.getTime() - 40 * 86_400_000),
      nextDueAt: snoozedUntil,
      archivedAt: null,
      now,
    }),
    "upcoming",
  );
  assert.equal(
    computeWarmth({
      cadenceDays: 30,
      lastContactedAt: new Date(now.getTime() - 40 * 86_400_000),
      nextDueAt: snoozedUntil,
      archivedAt: null,
      now,
    }),
    "warm",
  );

  const afterReachOut = computeNextDueAt({
    cadenceDays: 14,
    lastContactedAt: now,
    timezone: "UTC",
    now,
  });
  assert.ok(afterReachOut && afterReachOut.getTime() > now.getTime());

  // Warmth is warm (not "upcoming") when due is within 3 days but still future
  const soon = new Date(now.getTime() + 3 * 86_400_000);
  assert.equal(
    computeWarmth({
      cadenceDays: 30,
      lastContactedAt: now,
      nextDueAt: soon,
      archivedAt: null,
      now,
    }),
    "warm",
  );
  assert.equal(
    homeBucket({
      cadenceDays: 30,
      lastContactedAt: now,
      nextDueAt: soon,
      archivedAt: null,
      now,
    }),
    "upcoming",
  );
  const later = new Date(now.getTime() + 4 * 86_400_000);
  assert.equal(
    homeBucket({
      cadenceDays: 30,
      lastContactedAt: now,
      nextDueAt: later,
      archivedAt: null,
      now,
    }),
    "ok",
  );

  // Past nextDueAt but within one cadence → due (warmth + bucket)
  const pastDue = new Date(now.getTime() - 2 * 86_400_000);
  assert.equal(
    computeWarmth({
      cadenceDays: 30,
      lastContactedAt: new Date(now.getTime() - 32 * 86_400_000),
      nextDueAt: pastDue,
      archivedAt: null,
      now,
    }),
    "due",
  );
  assert.equal(
    homeBucket({
      cadenceDays: 30,
      lastContactedAt: new Date(now.getTime() - 32 * 86_400_000),
      nextDueAt: pastDue,
      archivedAt: null,
      now,
    }),
    "due",
  );

  // Past nextDueAt by ≥ one full cadence → overdue
  const longPast = new Date(now.getTime() - 40 * 86_400_000);
  assert.equal(
    computeWarmth({
      cadenceDays: 30,
      lastContactedAt: new Date(now.getTime() - 70 * 86_400_000),
      nextDueAt: longPast,
      archivedAt: null,
      now,
    }),
    "overdue",
  );

  assert.equal(
    homeBucket({
      cadenceDays: null,
      lastContactedAt: null,
      nextDueAt: null,
      archivedAt: null,
      now,
    }),
    null,
  );

  console.log("cadence.test.ts OK");
}

run();
