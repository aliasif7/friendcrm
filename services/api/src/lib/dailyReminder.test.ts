import assert from "node:assert/strict";
import {
  dailyReminderBody,
  isDailyReminderDue,
  isValidDailyReminderTime,
  localClock,
} from "./dailyReminder";

function run() {
  assert.equal(isValidDailyReminderTime("09:00"), true);
  assert.equal(isValidDailyReminderTime("00:00"), true);
  assert.equal(isValidDailyReminderTime("23:59"), true);
  assert.equal(isValidDailyReminderTime("24:00"), false);
  assert.equal(isValidDailyReminderTime("9:00"), false);
  assert.equal(isValidDailyReminderTime("09:60"), false);
  assert.equal(isValidDailyReminderTime(""), false);

  // 2026-12-15 14:00 UTC = 09:00 America/New_York (EST, UTC-5)
  const nineEt = new Date("2026-12-15T14:00:00.000Z");
  const clock = localClock(nineEt, "America/New_York");
  assert.equal(clock.localDate, "2026-12-15");
  assert.equal(clock.minutes, 9 * 60);

  const base = {
    enabled: true,
    time: "09:00",
    lastSentDate: null as string | null,
    timezone: "America/New_York",
  };

  // Disabled stays off even after the chosen time.
  assert.equal(
    isDailyReminderDue({ ...base, enabled: false, now: nineEt }).due,
    false,
  );

  // Before the chosen local time: not yet.
  assert.equal(
    isDailyReminderDue({
      ...base,
      now: new Date("2026-12-15T13:59:00.000Z"),
    }).due,
    false,
  );

  // At the chosen local time: due.
  assert.equal(isDailyReminderDue({ ...base, now: nineEt }).due, true);

  // Later the same local day (worker was down at 09:00): still due once.
  assert.equal(
    isDailyReminderDue({
      ...base,
      now: new Date("2026-12-15T20:00:00.000Z"),
    }).due,
    true,
  );

  // Already sent for this local date: not due again.
  assert.equal(
    isDailyReminderDue({
      ...base,
      lastSentDate: "2026-12-15",
      now: new Date("2026-12-15T20:00:00.000Z"),
    }).due,
    false,
  );

  // Next local day: due again after the time.
  assert.equal(
    isDailyReminderDue({
      ...base,
      lastSentDate: "2026-12-15",
      now: new Date("2026-12-16T14:00:00.000Z"),
    }).due,
    true,
  );

  // Same instant is still before 09:00 in Los Angeles (06:00 PST).
  assert.equal(
    isDailyReminderDue({
      ...base,
      timezone: "America/Los_Angeles",
      now: nineEt,
    }).due,
    false,
  );

  // Invalid stored time falls back to 09:00.
  assert.equal(
    isDailyReminderDue({ ...base, time: "nope", now: nineEt }).due,
    true,
  );

  // Unknown zone falls back to UTC rather than throwing.
  assert.equal(localClock(nineEt, "Not/AZone").minutes, 14 * 60);

  assert.equal(
    dailyReminderBody(0),
    "No one is due right now. Open Friend CRM to check in.",
  );
  assert.equal(dailyReminderBody(1), "1 person is due for a reach-out.");
  assert.equal(dailyReminderBody(3), "3 people are due for a reach-out.");

  console.log("dailyReminder.test.ts OK");
}

run();
