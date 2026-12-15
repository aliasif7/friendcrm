import { formatInTimeZone } from "date-fns-tz";

/** Default local time of day when a user turns the daily reminder on without picking a time. */
export const DEFAULT_DAILY_REMINDER_TIME = "09:00";

const TIME_RE = /^([01]\d|2[0-3]):([0-5]\d)$/;

/** True for 24h "HH:MM" strings such as "09:00" or "18:30". */
export function isValidDailyReminderTime(value: string): boolean {
  return TIME_RE.test(value);
}

function minutesOfDay(hhmm: string): number {
  const [h, m] = hhmm.split(":").map((part) => Number(part));
  return h * 60 + m;
}

export type LocalClock = {
  /** Local calendar date in the zone, YYYY-MM-DD. Used as the once-per-day key. */
  localDate: string;
  /** Minutes since local midnight. */
  minutes: number;
};

/**
 * Local date + clock for an instant in an IANA zone.
 * Falls back to UTC when the stored zone is not recognised (same spirit as cadence fallback).
 */
export function localClock(now: Date, timezone: string): LocalClock {
  let zone = timezone;
  try {
    formatInTimeZone(now, zone, "yyyy-MM-dd");
  } catch {
    zone = "UTC";
  }
  const localDate = formatInTimeZone(now, zone, "yyyy-MM-dd");
  const hhmm = formatInTimeZone(now, zone, "HH:mm");
  return { localDate, minutes: minutesOfDay(hhmm) };
}

/**
 * A daily reminder is due when it is enabled, the user's local clock has reached
 * the chosen time, and today's local date has not already been sent.
 * The worker polls on an interval, so delivery lands on the first tick at or after the time.
 */
export function isDailyReminderDue(input: {
  enabled: boolean;
  time: string;
  lastSentDate: string | null;
  timezone: string;
  now: Date;
}): { due: boolean; localDate: string } {
  const clock = localClock(input.now, input.timezone);
  if (!input.enabled) return { due: false, localDate: clock.localDate };
  const time = isValidDailyReminderTime(input.time)
    ? input.time
    : DEFAULT_DAILY_REMINDER_TIME;
  if (input.lastSentDate === clock.localDate) {
    return { due: false, localDate: clock.localDate };
  }
  return {
    due: clock.minutes >= minutesOfDay(time),
    localDate: clock.localDate,
  };
}

/** Short body for the single daily push. Never includes notes. */
export function dailyReminderBody(dueCount: number): string {
  if (dueCount <= 0) {
    return "No one is due right now. Open Friend CRM to check in.";
  }
  if (dueCount === 1) {
    return "1 person is due for a reach-out.";
  }
  return `${dueCount} people are due for a reach-out.`;
}
