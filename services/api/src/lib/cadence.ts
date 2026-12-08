import { addDays, startOfDay } from "date-fns";
import { toZonedTime, fromZonedTime } from "date-fns-tz";

export type WarmthStatus =
  | "no_cadence"
  | "never"
  | "due"
  | "overdue"
  | "warm"
  | "upcoming"
  | "archived";

export type HomeBucket = "overdue" | "due" | "upcoming" | "ok";

/**
 * Compute nextDueAt per PRD §8.1.
 * New contacts with cadence and no lastContactedAt → due immediately (now).
 */
export function computeNextDueAt(input: {
  cadenceDays: number | null | undefined;
  lastContactedAt: Date | null | undefined;
  createdAt?: Date | null;
  timezone: string;
  now?: Date;
}): Date | null {
  const { cadenceDays, lastContactedAt, timezone } = input;
  const now = input.now ?? new Date();

  if (cadenceDays == null) return null;

  if (!lastContactedAt) {
    // Founder default: due immediately
    return now;
  }

  const dueInstant = addDays(lastContactedAt, cadenceDays);
  try {
    const zoned = toZonedTime(dueInstant, timezone);
    const startLocal = startOfDay(zoned);
    return fromZonedTime(startLocal, timezone);
  } catch {
    // Fallback if timezone invalid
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
  if (!input.lastContactedAt) return "never";
  if (!input.nextDueAt) return "no_cadence";

  const nextDue = input.nextDueAt.getTime();
  const overdueThreshold = nextDue + input.cadenceDays * 86_400_000;

  if (now.getTime() >= overdueThreshold) return "overdue";
  if (now.getTime() >= nextDue) return "due";

  const sevenDays = 7 * 86_400_000;
  if (nextDue - now.getTime() <= sevenDays) return "upcoming";
  return "warm";
}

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

  // Never contacted with cadence → overdue bucket
  if (!input.lastContactedAt) return "overdue";

  if (now.getTime() >= overdueThreshold) return "overdue";
  if (now.getTime() >= nextDue) return "due";
  if (nextDue - now.getTime() <= 7 * 86_400_000) return "upcoming";
  return "ok";
}

export const CADENCE_PRESETS: Record<string, number> = {
  weekly: 7,
  biweekly: 14,
  monthly: 30,
  quarterly: 90,
};
