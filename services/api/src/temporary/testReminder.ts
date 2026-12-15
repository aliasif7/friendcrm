/**
 * TEMPORARY push-test helper.
 *
 * Schedules one FCM notification about 30 seconds after the signed-in user
 * asks for it. Remove this file, its route mount in app.ts, and the Settings
 * control when device push testing is done.
 *
 * Does not read or write reminder cadence, nextDueAt, or NotificationLog.
 */
import { Router } from "express";
import { z } from "zod";
import { prisma } from "../lib/prisma";
import { logger } from "../lib/logger";
import { AppError } from "../lib/errors";
import { asyncHandler } from "../middleware/asyncHandler";
import { requireAuth, AuthedRequest } from "../middleware/auth";
import { getPushMode, sendPushToTokens } from "../services/push";

export const TEST_REMINDER_DELAY_MS = 30_000;

export const TEST_REMINDER_COPY = {
  title: "Test reminder",
  body: "This is a test notification. If you can see this, push delivery is working.",
  data: { type: "test_reminder" },
} as const;

/**
 * Pick the registered device that should receive the test push.
 * A requested token must belong to this user. Otherwise use the most recently
 * updated registered token. Returns null when nothing is registered.
 */
export function selectTestReminderToken(
  registeredNewestFirst: string[],
  requestedToken?: string,
): string | null {
  if (registeredNewestFirst.length === 0) return null;
  if (requestedToken) {
    return registeredNewestFirst.includes(requestedToken) ? requestedToken : null;
  }
  return registeredNewestFirst[0] ?? null;
}

export function scheduleTestReminder(
  userId: string,
  token: string,
  delayMs: number = TEST_REMINDER_DELAY_MS,
  send: typeof sendPushToTokens = sendPushToTokens,
): void {
  const timer = setTimeout(() => {
    void send([token], {
      title: TEST_REMINDER_COPY.title,
      body: TEST_REMINDER_COPY.body,
      data: { ...TEST_REMINDER_COPY.data },
    })
      .then((status) => {
        logger.info(
          { userId, status, note: "temporary_test_reminder" },
          "temporary test reminder finished",
        );
      })
      .catch((err) => {
        logger.error({ err, userId }, "temporary test reminder failed");
      });
  }, delayMs);
  timer.unref();
}

const router = Router();

router.use(requireAuth);

router.post(
  "/test-reminder",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = z
      .object({
        token: z.string().min(10).max(512).optional(),
      })
      .parse(req.body ?? {});

    const devices = await prisma.devicePushToken.findMany({
      where: { userId },
      orderBy: { updatedAt: "desc" },
      select: { token: true },
    });

    if (devices.length === 0) {
      throw new AppError(
        409,
        "no_push_token",
        "This account has no registered push token. Enable push notifications on this device, then try again.",
      );
    }

    const token = selectTestReminderToken(
      devices.map((device) => device.token),
      body.token,
    );
    if (!token) {
      throw new AppError(
        409,
        "no_push_token",
        "This device is not registered for push notifications. Enable push notifications, then try again.",
      );
    }

    scheduleTestReminder(userId, token);

    return res.status(202).json({
      scheduled: true,
      delaySeconds: TEST_REMINDER_DELAY_MS / 1000,
      pushMode: getPushMode(),
      message: "Test reminder scheduled. It should arrive in about 30 seconds.",
    });
  }),
);

export default router;
