import assert from "node:assert/strict";
import { computeNextDueAt, homeBucket } from "./cadence";

function run() {
  const now = new Date("2026-12-07T15:00:00.000Z");

  const dueNow = computeNextDueAt({
    cadenceDays: 30,
    lastContactedAt: null,
    timezone: "America/New_York",
    now,
  });
  assert.equal(dueNow?.toISOString(), now.toISOString());

  const bucket = homeBucket({
    cadenceDays: 14,
    lastContactedAt: null,
    nextDueAt: now,
    archivedAt: null,
    now,
  });
  assert.equal(bucket, "overdue");

  const afterReachOut = computeNextDueAt({
    cadenceDays: 14,
    lastContactedAt: now,
    timezone: "UTC",
    now,
  });
  assert.ok(afterReachOut && afterReachOut.getTime() > now.getTime());

  console.log("cadence.test.ts OK");
}

run();
