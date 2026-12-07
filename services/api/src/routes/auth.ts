import { Router } from "express";
import bcrypt from "bcryptjs";
import { z } from "zod";
import rateLimit from "express-rate-limit";
import { prisma } from "../lib/prisma";
import { AppError } from "../lib/errors";
import { asyncHandler } from "../middleware/asyncHandler";
import {
  generateOpaqueToken,
  hashToken,
  passwordResetExpiryDate,
  refreshExpiryDate,
  signAccessToken,
} from "../lib/tokens";
import { serializeUser } from "../services/serialize";
import { sendPasswordResetEmail } from "../services/email";
import { env } from "../lib/env";
import { requireAuth, AuthedRequest } from "../middleware/auth";

const router = Router();

const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 50,
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: { code: "rate_limited", message: "Too many requests" } },
});

const signupSchema = z.object({
  email: z.string().email().max(320),
  password: z.string().min(8).max(128),
  timezone: z.string().min(1).max(64).optional(),
  displayName: z.string().min(1).max(120).optional(),
});

const loginSchema = z.object({
  email: z.string().email().max(320),
  password: z.string().min(1).max(128),
});

async function issueTokens(userId: string, email: string) {
  const accessToken = signAccessToken(userId, email);
  const refreshToken = generateOpaqueToken();
  await prisma.refreshToken.create({
    data: {
      userId,
      tokenHash: hashToken(refreshToken),
      expiresAt: refreshExpiryDate(),
    },
  });
  return { accessToken, refreshToken };
}

router.post(
  "/signup",
  authLimiter,
  asyncHandler(async (req, res) => {
    const body = signupSchema.parse(req.body);
    const email = body.email.trim().toLowerCase();
    const existing = await prisma.user.findUnique({ where: { email } });
    if (existing && !existing.deletedAt) {
      throw new AppError(409, "email_taken", "Email already registered");
    }

    const passwordHash = await bcrypt.hash(body.password, 12);

    if (existing?.deletedAt) {
      // Revive soft-deleted account with new credentials
      const user = await prisma.user.update({
        where: { id: existing.id },
        data: {
          passwordHash,
          timezone: body.timezone ?? "UTC",
          displayName: body.displayName ?? null,
          deletedAt: null,
        },
      });
      const tokens = await issueTokens(user.id, user.email);
      return res.status(201).json({ user: serializeUser(user), ...tokens });
    }

    const user = await prisma.user.create({
      data: {
        email,
        passwordHash,
        timezone: body.timezone ?? "UTC",
        displayName: body.displayName ?? null,
      },
    });
    const tokens = await issueTokens(user.id, user.email);
    return res.status(201).json({ user: serializeUser(user), ...tokens });
  }),
);

router.post(
  "/login",
  authLimiter,
  asyncHandler(async (req, res) => {
    const body = loginSchema.parse(req.body);
    const email = body.email.trim().toLowerCase();
    const user = await prisma.user.findFirst({
      where: { email, deletedAt: null },
    });
    if (!user) {
      throw new AppError(401, "invalid_credentials", "Invalid email or password");
    }
    const ok = await bcrypt.compare(body.password, user.passwordHash);
    if (!ok) {
      throw new AppError(401, "invalid_credentials", "Invalid email or password");
    }
    const tokens = await issueTokens(user.id, user.email);
    return res.json({ user: serializeUser(user), ...tokens });
  }),
);

router.post(
  "/refresh",
  authLimiter,
  asyncHandler(async (req, res) => {
    const body = z.object({ refreshToken: z.string().min(10) }).parse(req.body);
    const tokenHash = hashToken(body.refreshToken);
    const stored = await prisma.refreshToken.findUnique({ where: { tokenHash } });
    if (!stored || stored.revokedAt || stored.expiresAt < new Date()) {
      throw new AppError(401, "invalid_refresh", "Invalid refresh token");
    }
    const user = await prisma.user.findFirst({
      where: { id: stored.userId, deletedAt: null },
    });
    if (!user) {
      throw new AppError(401, "invalid_refresh", "Invalid refresh token");
    }

    // Rotate refresh token
    await prisma.refreshToken.update({
      where: { id: stored.id },
      data: { revokedAt: new Date() },
    });
    const tokens = await issueTokens(user.id, user.email);
    return res.json({ user: serializeUser(user), ...tokens });
  }),
);

router.post(
  "/logout",
  requireAuth,
  asyncHandler(async (req, res) => {
    const body = z
      .object({ refreshToken: z.string().min(10).optional() })
      .parse(req.body ?? {});
    const userId = (req as AuthedRequest).userId;
    if (body.refreshToken) {
      await prisma.refreshToken.updateMany({
        where: { userId, tokenHash: hashToken(body.refreshToken), revokedAt: null },
        data: { revokedAt: new Date() },
      });
    } else {
      await prisma.refreshToken.updateMany({
        where: { userId, revokedAt: null },
        data: { revokedAt: new Date() },
      });
    }
    return res.status(204).send();
  }),
);

router.post(
  "/forgot-password",
  authLimiter,
  asyncHandler(async (req, res) => {
    const body = z.object({ email: z.string().email() }).parse(req.body);
    const email = body.email.trim().toLowerCase();
    const user = await prisma.user.findFirst({ where: { email, deletedAt: null } });

    // Always 202 to avoid account enumeration
    if (user) {
      const raw = generateOpaqueToken();
      await prisma.passwordResetToken.create({
        data: {
          userId: user.id,
          tokenHash: hashToken(raw),
          expiresAt: passwordResetExpiryDate(),
        },
      });
      const resetUrl = `${env.APP_RESET_URL}?token=${encodeURIComponent(raw)}`;
      await sendPasswordResetEmail(user.email, resetUrl);
    }

    return res.status(202).json({ ok: true });
  }),
);

router.post(
  "/reset-password",
  authLimiter,
  asyncHandler(async (req, res) => {
    const body = z
      .object({
        token: z.string().min(10),
        newPassword: z.string().min(8).max(128),
      })
      .parse(req.body);

    const tokenHash = hashToken(body.token);
    const stored = await prisma.passwordResetToken.findUnique({ where: { tokenHash } });
    if (!stored || stored.usedAt || stored.expiresAt < new Date()) {
      throw new AppError(400, "invalid_reset_token", "Invalid or expired reset token");
    }

    const passwordHash = await bcrypt.hash(body.newPassword, 12);
    await prisma.$transaction([
      prisma.user.update({
        where: { id: stored.userId },
        data: { passwordHash },
      }),
      prisma.passwordResetToken.update({
        where: { id: stored.id },
        data: { usedAt: new Date() },
      }),
      prisma.refreshToken.updateMany({
        where: { userId: stored.userId, revokedAt: null },
        data: { revokedAt: new Date() },
      }),
    ]);

    return res.json({ ok: true });
  }),
);

export default router;
