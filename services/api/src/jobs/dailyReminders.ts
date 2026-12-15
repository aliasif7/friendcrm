import { prisma } from "../lib/prisma";
import { logger } from "../lib/logger";
import { dailyReminderBody, isDailyReminderDue } from "../lib/dailyReminder";
import { sendPushToTokens } from "../services/push";

/**
 * Daily reminder job.
 *
 * For each user with dailyReminderEnabled, once the local clock (user timezone)
 * reaches dailyReminderTime and today's local date has not been sent, deliver
 * one push through the same FCM path as due notifications (sendPushToTokens).
 *
 * The day is claimed before sending so overlapping workers cannot double-send.
 * Users with no registered device are left unclaimed so a later registration
 * the same day can still receive the reminder. A failed send releases the claim.
 */
export async function runDailyRemindersJob(now = new Date()): Promise<{
  candidates: number;
  sent: number;
  stubbed: number;
  failed: number;
  skipped: number;
}> {
  const users = await prisma.user.findMany({
    where: { dailyReminderEnabled: true, deletedAt: null },
    select: {
      id: true,
      timezone: true,
      dailyReminderEnabled: true,
      dailyReminderTime: true,
      lastDailyReminderDate: true,
      devicePushTokens: { select: { token: true } },
    },
  });

  let sent = 0;
  let stubbed = 0;
  let failed = 0;
  let skipped = 0;

  for (const user of users) {
    const decision = isDailyReminderDue({
      enabled: user.dailyReminderEnabled,
      time: user.dailyReminderTime,
      lastSentDate: user.lastDailyReminderDate,
      timezone: user.timezone,
      now,
    });
    if (!decision.due) {
      skipped += 1;
      continue;
    }

    const tokens = user.devicePushTokens.map((d) => d.token);
    if (tokens.length === 0) {
      skipped += 1;
      continue;
    }

    const previous = user.lastDailyReminderDate;
    const claimed = await prisma.user.updateMany({
      where: {
        id: user.id,
        dailyReminderEnabled: true,
        OR: [
          { lastDailyReminderDate: null },
          { lastDailyReminderDate: { not: decision.localDate } },
        ],
      },
      data: { lastDailyReminderDate: decision.localDate },
    });
    if (claimed.count === 0) {
      skipped += 1;
      continue;
    }

    const dueCount = await prisma.contact.count({
      where: {
        userId: user.id,
        archivedAt: null,
        cadenceDays: { not: null },
        nextDueAt: { lte: now },
        OR: [{ mutedUntil: null }, { mutedUntil: { lt: now } }],
      },
    });

    const status = await sendPushToTokens(tokens, {
      title: "Daily reminder",
      body: dailyReminderBody(dueCount),
      data: { type: "daily_reminder" },
    });

    if (status === "failed") {
      await prisma.user.update({
        where: { id: user.id },
        data: { lastDailyReminderDate: previous },
      });
      failed += 1;
      continue;
    }

    if (status === "sent") sent += 1;
    else stubbed += 1;
  }

  const summary = {
    candidates: users.length,
    sent,
    stubbed,
    failed,
    skipped,
  };
  logger.info(summary, "daily reminders job finished");
  return summary;
}
