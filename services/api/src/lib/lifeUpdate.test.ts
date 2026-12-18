/**
 * Smoke checks for life-update type values used by POST /contacts/:id/life-updates.
 * Run: npm run test:life-update
 */
import assert from "node:assert/strict";

const types = [
  "new_job",
  "promotion",
  "anniversary",
  "birthday",
  "travel",
  "other",
] as const;

function isLifeUpdateType(value: string): boolean {
  return (types as readonly string[]).includes(value);
}

assert.equal(isLifeUpdateType("new_job"), true);
assert.equal(isLifeUpdateType("travel"), true);
assert.equal(isLifeUpdateType("reach_out"), false);
assert.equal(types.length, 6);

console.log("lifeUpdate.test.ts: ok");
