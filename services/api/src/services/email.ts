import nodemailer from "nodemailer";
import { env } from "../lib/env";
import { logger } from "../lib/logger";

export async function sendPasswordResetEmail(to: string, resetUrl: string): Promise<"sent" | "stubbed"> {
  const subject = "Reset your Friend CRM password";
  const text = `Reset your password using this link (expires in 1 hour):\n\n${resetUrl}\n\nIf you did not request this, ignore this email.`;
  const html = `<p>Reset your password using this link (expires in 1 hour):</p><p><a href="${resetUrl}">${resetUrl}</a></p><p>If you did not request this, ignore this email.</p>`;

  if (env.RESEND_API_KEY) {
    try {
      const res = await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${env.RESEND_API_KEY}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          from: env.EMAIL_FROM || env.SMTP_FROM,
          to: [to],
          subject,
          text,
          html,
        }),
      });
      if (!res.ok) {
        const body = await res.text();
        logger.error({ status: res.status, body }, "Resend email failed");
        throw new Error("Resend failed");
      }
      return "sent";
    } catch (err) {
      logger.error({ err }, "Resend email error; falling back to stub log");
    }
  }

  if (env.SMTP_HOST) {
    try {
      const transporter = nodemailer.createTransport({
        host: env.SMTP_HOST,
        port: env.SMTP_PORT,
        secure: env.SMTP_PORT === 465,
        auth: env.SMTP_USER
          ? { user: env.SMTP_USER, pass: env.SMTP_PASS }
          : undefined,
      });
      await transporter.sendMail({
        from: env.SMTP_FROM,
        to,
        subject,
        text,
        html,
      });
      return "sent";
    } catch (err) {
      logger.error({ err }, "SMTP email error; falling back to stub log");
    }
  }

  logger.info(
    { to, resetUrl, note: "EMAIL_STUB" },
    "Password reset email stubbed (set SMTP_* or RESEND_API_KEY to send)",
  );
  return "stubbed";
}
