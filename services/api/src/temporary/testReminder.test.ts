/**
 * TEMPORARY checks for the 30-second test reminder helper.
 * Run: npx tsx src/temporary/testReminder.test.ts
 */
import assert from "node:assert/strict";

process.env.DATABASE_URL =
  process.env.DATABASE_URL ??
  "postgresql://friendcrm:friendcrm@localhost:5432/friendcrm?schema=public";
process.env.JWT_ACCESS_SECRET =
  process.env.JWT_ACCESS_SECRET ?? "test-access-secret-16";
process.env.JWT_REFRESH_SECRET =
  process.env.JWT_REFRESH_SECRET ?? "test-refresh-secret-16";

async function main() {
  const {
    TEST_REMINDER_COPY,
    TEST_REMINDER_DELAY_MS,
    scheduleTestReminder,
    selectTestReminderToken,
  } = await import("./testReminder");
  assert.equal(TEST_REMINDER_DELAY_MS, 30_000);
  assert.match(TEST_REMINDER_COPY.title, /test/i);
  assert.match(TEST_REMINDER_COPY.body, /test/i);
  assert.equal(TEST_REMINDER_COPY.data.type, "test_reminder");

  assert.equal(selectTestReminderToken([]), null);
  assert.equal(selectTestReminderToken([], "device-token-1"), null);
  assert.equal(selectTestReminderToken(["newest", "older"]), "newest");
  assert.equal(selectTestReminderToken(["newest", "older"], "older"), "older");
  assert.equal(selectTestReminderToken(["newest"], "missing-token"), null);

  const sent: Array<{ tokens: string[]; title: string; body: string }> = [];
  scheduleTestReminder(
    "user-1",
    "device-token-1",
    20,
    async (tokens, payload) => {
      sent.push({ tokens, title: payload.title, body: payload.body });
      return "stubbed";
    },
  );
  assert.equal(sent.length, 0);
  await new Promise((resolve) => setTimeout(resolve, 60));
  assert.equal(sent.length, 1);
  assert.deepEqual(sent[0]?.tokens, ["device-token-1"]);
  assert.equal(sent[0]?.title, TEST_REMINDER_COPY.title);
  assert.match(sent[0]?.body ?? "", /test/i);

  console.log("temporary test reminder checks passed");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
