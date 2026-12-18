import { addDays, startOfDay } from "date-fns";
import { toZonedTime, fromZonedTime } from "date-fns-tz";

/**
 * Cadence / warmth / home-bucket rules (PRD §§7.4, 8).
 *
 * - cadenceDays null → no reminders; warmth = no_cadence; Home lists under warm.
 * - New contact with cadence and no lastContactedAt → nextDueAt = now (due immediately).
 * - After a reach-out / last contact: nextDueAt = start of local day(lastContactedAt + cadenceDays)
 *   in the user's IANA timezone.
 * - Warmth (relationship state): no_cadence | never | due | overdue | warm | archived.
 * - Home buckets (list sections): overdue | due | upcoming | ok.
 *   "upcoming" is a Home concept only — not a warmth value.
 * - Overdue band: now >= nextDueAt + cadenceDays, or never contacted while still due.
 * - Due band: now >= nextDueAt but not yet Overdue.
 * - Upcoming: nextDueAt within the next 3 days and still in the future.
 * - Snooze only advances nextDueAt (no ReachOutEvent); never-contacted + future
 *   nextDueAt → upcoming/ok + warmth warm until the snooze ends.
 */

/** PRD §7.4 display warmth — do not add Home-only labels here. */
export type WarmthStatus =
  | "no_cadence"
  | "never"
  | "due"
  | "overdue"
  | "warm"
  | "archived";

export type HomeBucket = "overdue" | "due" | "upcoming" | "ok";

/** Home "Coming up" includes a future hello due within this window. */
export const UPCOMING_WITHIN_MS = 3 * 86_400_000;

/** Named presets → cadenceDays. Custom = any int 1–365 supplied by the client. */
export const CADENCE_PRESETS = {
  weekly: 7,
  biweekly: 14,
  monthly: 30,
  quarterly: 90,
  semiannual: 180,
} as const;

export type CadencePreset = keyof typeof CADENCE_PRESETS;

/**
 * Compute nextDueAt per PRD §8.1.
 * Cadence + no lastContactedAt → due immediately (`now`).
 */
export function computeNextDueAt(input: {
  cadenceDays: number | null | undefined;
  lastContactedAt: Date | null | undefined;
  timezone: string;
  now?: Date;
}): Date | null {
  const { cadenceDays, lastContactedAt, timezone } = input;
  const now = input.now ?? new Date();

  if (cadenceDays == null) return null;

  if (!lastContactedAt) {
    return now;
  }

  const dueInstant = addDays(lastContactedAt, cadenceDays);
  try {
    const zoned = toZonedTime(dueInstant, timezone);
    const startLocal = startOfDay(zoned);
    return fromZonedTime(startLocal, timezone);
  } catch {
    // Invalid IANA zone → UTC calendar day fallback
    return startOfDay(dueInstant);
  }
}

export function computeWarmth(input: {
  cadenceDays: number | null | undefined;
  lastContactedAt: Date | null | undefined;
  nextDueAt: Date | null | undefined;
  archivedAt: Date | null | undefined;
  now?: Date;
}): WarmthStatus {
  const now = input.now ?? new Date();
  if (input.archivedAt) return "archived";
  if (input.cadenceDays == null) return "no_cadence";
  if (!input.nextDueAt) return "no_cadence";

  const nextDue = input.nextDueAt.getTime();
  // Never contacted: still "never" while due; snooze (future nextDueAt) → warm
  // so Home can defer without logging a reach-out (PRD §8.4).
  if (!input.lastContactedAt) {
    if (now.getTime() < nextDue) return "warm";
    return "never";
  }

  const overdueThreshold = nextDue + input.cadenceDays * 86_400_000;

  if (now.getTime() >= overdueThreshold) return "overdue";
  if (now.getTime() >= nextDue) return "due";
  return "warm";
}

/**
 * Home section membership. Returns null when archived or when there is no cadence
 * (client still lists no-cadence people under Home "warm").
 */
export function homeBucket(input: {
  cadenceDays: number | null | undefined;
  lastContactedAt: Date | null | undefined;
  nextDueAt: Date | null | undefined;
  archivedAt: Date | null | undefined;
  now?: Date;
}): HomeBucket | null {
  if (input.archivedAt) return null;
  if (input.cadenceDays == null || !input.nextDueAt) return null;

  const now = input.now ?? new Date();
  const nextDue = input.nextDueAt.getTime();
  const overdueThreshold = nextDue + input.cadenceDays * 86_400_000;

  // Never contacted + still due → overdue (PRD §7.4). After snooze, nextDueAt is
  // in the future — respect that so defer does not look like a logged reach-out.
  if (!input.lastContactedAt) {
    if (now.getTime() < nextDue) {
      if (nextDue - now.getTime() <= UPCOMING_WITHIN_MS) return "upcoming";
      return "ok";
    }
    return "overdue";
  }

  if (now.getTime() >= overdueThreshold) return "overdue";
  if (now.getTime() >= nextDue) return "due";
  if (nextDue - now.getTime() <= UPCOMING_WITHIN_MS) return "upcoming";
  return "ok";
}
