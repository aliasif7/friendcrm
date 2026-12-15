import { NotificationStatus } from "@prisma/client";
import { prisma } from "../lib/prisma";
import { logger } from "../lib/logger";
import { sendPushToTokens } from "../services/push";

function dueCycleKey(groupId: string, nextDueAt: Date): string {
  return `${groupId}:${nextDueAt.toISOString()}`;
}

/**
 * Group due-reminder worker.
 *
 * Selects groups with cadence where nextDueAt <= now and not muted,
 * then sends at most one push per (groupId, nextDueAt) cycle.
 * Copy: "Time to message {name}"; body lists member count.
 * Data payload: { groupId } for deep link.
 */
export async function runGroupDueNotificationsJob(): Promise<{
  candidates: number;
  sent: number;
  stubbed: number;
  failed: number;
  skipped: number;
}> {
  const now = new Date();
  const groups = await prisma.contactGroup.findMany({
    where: {
      cadenceDays: { not: null },
      nextDueAt: { lte: now },
      OR: [{ mutedUntil: null }, { mutedUntil: { lt: now } }],
    },
    include: {
      _count: { select: { members: true } },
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

  for (const group of groups) {
    if (group.user.deletedAt) {
      skipped += 1;
      continue;
    }
    if (!group.nextDueAt) {
      skipped += 1;
      continue;
    }

    const key = dueCycleKey(group.id, group.nextDueAt);
    const existing = await prisma.groupNotificationLog.findUnique({
      where: {
        groupId_dueCycleKey: {
          groupId: group.id,
          dueCycleKey: key,
        },
      },
    });
    if (existing) {
      skipped += 1;
      continue;
    }

    const memberCount = group._count.members;
    const title = `Time to message ${group.name}`;
    const body =
      memberCount === 0
        ? "Open Ember when you have a quiet moment"
        : memberCount === 1
          ? "1 person in this group"
          : `${memberCount} people in this group`;

    const tokens = group.user.devicePushTokens.map((d) => d.token);
    const status = await sendPushToTokens(tokens, {
      title,
      body,
      data: { groupId: group.id },
    });

    const dbStatus: NotificationStatus =
      status === "sent" ? "sent" : status === "stubbed" ? "stubbed" : "failed";

    try {
      await prisma.groupNotificationLog.create({
        data: {
          userId: group.userId,
          groupId: group.id,
          dueCycleKey: key,
          status: dbStatus,
        },
      });
    } catch (err) {
      logger.warn({ err, groupId: group.id }, "group notification log race; skipping");
      skipped += 1;
      continue;
    }

    if (dbStatus === "sent") sent += 1;
    else if (dbStatus === "stubbed") stubbed += 1;
    else failed += 1;
  }

  const summary = {
    candidates: groups.length,
    sent,
    stubbed,
    failed,
    skipped,
  };
  logger.info(summary, "group due notifications job finished");
  return summary;
}
