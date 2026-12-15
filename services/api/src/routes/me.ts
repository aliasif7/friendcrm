import { Router } from "express";
import { z } from "zod";
import { prisma } from "../lib/prisma";
import { asyncHandler } from "../middleware/asyncHandler";
import { requireAuth, AuthedRequest } from "../middleware/auth";
import { serializeUser } from "../services/serialize";
import { AppError } from "../lib/errors";
import { isValidDailyReminderTime } from "../lib/dailyReminder";

const router = Router();

router.use(requireAuth);

router.get(
  "/",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const user = await prisma.user.findFirstOrThrow({
      where: { id: userId, deletedAt: null },
    });
    return res.json({ user: serializeUser(user) });
  }),
);

router.patch(
  "/",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = z
      .object({
        timezone: z.string().min(1).max(64).optional(),
        displayName: z.string().min(1).max(120).nullable().optional(),
        dailyReminderEnabled: z.boolean().optional(),
        dailyReminderTime: z
          .string()
          .refine(isValidDailyReminderTime, "Use 24-hour HH:MM")
          .optional(),
      })
      .parse(req.body);

    if (
      body.timezone === undefined &&
      body.displayName === undefined &&
      body.dailyReminderEnabled === undefined &&
      body.dailyReminderTime === undefined
    ) {
      throw new AppError(422, "validation_error", "No fields to update");
    }

    const user = await prisma.user.update({
      where: { id: userId },
      data: {
        ...(body.timezone !== undefined ? { timezone: body.timezone } : {}),
        ...(body.displayName !== undefined ? { displayName: body.displayName } : {}),
        ...(body.dailyReminderEnabled !== undefined
          ? { dailyReminderEnabled: body.dailyReminderEnabled }
          : {}),
        ...(body.dailyReminderTime !== undefined
          ? { dailyReminderTime: body.dailyReminderTime }
          : {}),
      },
    });
    return res.json({ user: serializeUser(user) });
  }),
);

router.delete(
  "/",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    // PRD: immediate hard cascade (contacts, events, tokens). No soft-delete hold.
    await prisma.user.delete({ where: { id: userId } });
    return res.status(204).send();
  }),
);

router.post(
  "/devices",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = z
      .object({
        token: z.string().min(10).max(512),
        platform: z.enum(["ios", "android"]),
      })
      .parse(req.body);

    const device = await prisma.devicePushToken.upsert({
      where: {
        userId_token: { userId, token: body.token },
      },
      create: {
        userId,
        token: body.token,
        platform: body.platform,
      },
      update: {
        platform: body.platform,
      },
    });

    return res.status(201).json({
      device: {
        id: device.id,
        platform: device.platform,
        updatedAt: device.updatedAt.toISOString(),
      },
    });
  }),
);

router.delete(
  "/devices",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = z
      .object({
        token: z.string().min(10).max(512),
      })
      .parse(req.body);

    await prisma.devicePushToken.deleteMany({
      where: { userId, token: body.token },
    });

    return res.status(204).send();
  }),
);

export default router;
