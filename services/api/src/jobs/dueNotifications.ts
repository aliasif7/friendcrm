import { NotificationStatus } from "@prisma/client";
import { prisma } from "../lib/prisma";
import { logger } from "../lib/logger";
import { sendPushToTokens } from "../services/push";

function dueCycleKey(contactId: string, nextDueAt: Date): string {
  return `${contactId}:${nextDueAt.toISOString()}`;
}

/**
 * Due-reminder worker (PRD §8.2 / P4).
 *
 * Selects Active contacts with cadence where nextDueAt <= now and not muted,
 * then sends at most one push per (contactId, nextDueAt) cycle via NotificationLog.
 * Copy: title "Time to reach out to {name}"; body is howYouKnowThem (≤80) or a generic line —
 * never full notes. Data payload: { contactId } for deep link.
 */
export async function runDueNotificationsJob(): Promise<{
  candidates: number;
  sent: number;
  stubbed: number;
  failed: number;
  skipped: number;
}> {
  const now = new Date();
  const contacts = await prisma.contact.findMany({
    where: {
      archivedAt: null,
      cadenceDays: { not: null },
      nextDueAt: { lte: now },
      OR: [{ mutedUntil: null }, { mutedUntil: { lt: now } }],
    },
    include: {
      user: {
        select: {
          id: true,
          deletedAt: true,
          devicePushTokens: { select: { token: true } },
        },
      },
    },
  });

  let sent = 0;
  let stubbed = 0;
  let failed = 0;
  let skipped = 0;

  for (const contact of contacts) {
    if (contact.user.deletedAt) {
      skipped += 1;
      continue;
    }
    if (!contact.nextDueAt) {
      skipped += 1;
      continue;
    }

    const key = dueCycleKey(contact.id, contact.nextDueAt);
    const existing = await prisma.notificationLog.findUnique({
      where: {
        contactId_dueCycleKey: {
          contactId: contact.id,
          dueCycleKey: key,
        },
      },
    });
    if (existing) {
      skipped += 1;
      continue;
    }

    const title = `It's been a while with ${contact.name}`;
    const body =
      (contact.howYouKnowThem && contact.howYouKnowThem.slice(0, 80)) ||
      "Open Ember when you have a quiet moment";

    const tokens = contact.user.devicePushTokens.map((d) => d.token);
    const status = await sendPushToTokens(tokens, {
      title,
      body,
      data: { contactId: contact.id },
    });

    const dbStatus: NotificationStatus =
      status === "sent" ? "sent" : status === "stubbed" ? "stubbed" : "failed";

    try {
      await prisma.notificationLog.create({
        data: {
          userId: contact.userId,
          contactId: contact.id,
          dueCycleKey: key,
          status: dbStatus,
        },
      });
    } catch (err) {
      // Unique race — another worker already logged this cycle
      logger.warn({ err, contactId: contact.id }, "notification log race; skipping");
      skipped += 1;
      continue;
    }

    if (dbStatus === "sent") sent += 1;
    else if (dbStatus === "stubbed") stubbed += 1;
    else failed += 1;
  }

  const summary = {
    candidates: contacts.length,
    sent,
    stubbed,
    failed,
    skipped,
  };
  logger.info(summary, "due notifications job finished");
  return summary;
}
