import crypto from "crypto";
import jwt from "jsonwebtoken";
import { env } from "./env";

export type AccessClaims = {
  sub: string;
  email: string;
  type: "access";
};

export function signAccessToken(userId: string, email: string): string {
  const claims: AccessClaims = { sub: userId, email, type: "access" };
  return jwt.sign(claims, env.JWT_ACCESS_SECRET, {
    expiresIn: env.JWT_ACCESS_TTL as jwt.SignOptions["expiresIn"],
  });
}

export function verifyAccessToken(token: string): AccessClaims {
  const payload = jwt.verify(token, env.JWT_ACCESS_SECRET) as AccessClaims;
  if (payload.type !== "access") {
    throw new Error("Invalid token type");
  }
  return payload;
}

export function generateOpaqueToken(): string {
  return crypto.randomBytes(32).toString("base64url");
}

export function hashToken(token: string): string {
  return crypto.createHash("sha256").update(token).digest("hex");
}

export function refreshExpiryDate(): Date {
  // Parse simple Nd / Nh / Nm durations; default 30d
  const ttl = env.JWT_REFRESH_TTL;
  const match = /^(\d+)([dhms])$/.exec(ttl);
  const now = Date.now();
  if (!match) {
    return new Date(now + 30 * 24 * 60 * 60 * 1000);
  }
  const n = Number(match[1]);
  const unit = match[2];
  const mult =
    unit === "d" ? 86_400_000 : unit === "h" ? 3_600_000 : unit === "m" ? 60_000 : 1000;
  return new Date(now + n * mult);
}

export function passwordResetExpiryDate(): Date {
  return new Date(Date.now() + 60 * 60 * 1000); // 1 hour
}
