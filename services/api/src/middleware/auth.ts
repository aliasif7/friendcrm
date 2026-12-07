import { NextFunction, Request, Response } from "express";
import { AppError, sendError } from "../lib/errors";
import { prisma } from "../lib/prisma";
import { verifyAccessToken } from "../lib/tokens";

export type AuthedRequest = Request & {
  userId: string;
  userEmail: string;
};

export async function requireAuth(req: Request, res: Response, next: NextFunction) {
  try {
    const header = req.headers.authorization;
    if (!header?.startsWith("Bearer ")) {
      throw new AppError(401, "unauthorized", "Missing access token");
    }
    const token = header.slice("Bearer ".length).trim();
    let claims;
    try {
      claims = verifyAccessToken(token);
    } catch {
      throw new AppError(401, "unauthorized", "Invalid or expired access token");
    }

    const user = await prisma.user.findFirst({
      where: { id: claims.sub, deletedAt: null },
      select: { id: true, email: true },
    });
    if (!user) {
      throw new AppError(401, "unauthorized", "User not found");
    }

    (req as AuthedRequest).userId = user.id;
    (req as AuthedRequest).userEmail = user.email;
    next();
  } catch (err) {
    sendError(res, err);
  }
}
