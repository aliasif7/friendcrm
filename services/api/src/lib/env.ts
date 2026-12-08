import dotenv from "dotenv";
import { z } from "zod";

dotenv.config();

const envSchema = z.object({
  DATABASE_URL: z.string().min(1),
  PORT: z.coerce.number().default(3000),
  NODE_ENV: z.enum(["development", "test", "production"]).default("development"),
  CORS_ORIGIN: z.string().default("*"),
  JWT_ACCESS_SECRET: z.string().min(16),
  JWT_REFRESH_SECRET: z.string().min(16),
  JWT_ACCESS_TTL: z.string().default("15m"),
  JWT_REFRESH_TTL: z.string().default("30d"),
  APP_RESET_URL: z.string().default("friendcrm://reset-password"),
  PUBLIC_API_URL: z.string().default("http://localhost:3000"),
  SMTP_HOST: z.string().optional().default(""),
  SMTP_PORT: z.coerce.number().default(587),
  SMTP_USER: z.string().optional().default(""),
  SMTP_PASS: z.string().optional().default(""),
  SMTP_FROM: z.string().default("Friend CRM <noreply@friendcrm.local>"),
  RESEND_API_KEY: z.string().optional().default(""),
  EMAIL_FROM: z.string().optional().default(""),
  // Friend CRM native FCM credentials
  FIREBASE_SERVICE_ACCOUNT_PATH: z.string().optional().default(""),
  FIREBASE_SERVICE_ACCOUNT_JSON: z.string().optional().default(""),
  // DocAlert-compatible aliases (same Firebase project / service account)
  FIREBASE_PROJECT_ID: z.string().optional().default(""),
  GOOGLE_APPLICATION_CREDENTIALS: z.string().optional().default(""),
  FIREBASE_CLIENT_EMAIL: z.string().optional().default(""),
  FIREBASE_PRIVATE_KEY: z.string().optional().default(""),
  WORKER_ENABLED: z
    .string()
    .optional()
    .default("true")
    .transform((v) => v !== "false" && v !== "0"),
  WORKER_INTERVAL_MS: z.coerce.number().default(900_000),
  EMBED_WORKER: z
    .string()
    .optional()
    .default("true")
    .transform((v) => v !== "false" && v !== "0"),
});

export const env = envSchema.parse(process.env);
export type Env = z.infer<typeof envSchema>;
