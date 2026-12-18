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
  SMTP_FROM: z.string().default("Ember <noreply@friendcrm.local>"),
  RESEND_API_KEY: z.string().optional().default(""),
  EMAIL_FROM: z.string().optional().default(""),
  // Friend CRM native FCM credentials
  FIREBASE_SERVICE_ACCOUNT_PATH: z.string().optional().default(""),
  FIREBASE_SERVICE_ACCOUNT_JSON: z.string().optional().default(""),
  // Alternate Firebase ops aliases (same names as common FCM layouts)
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
  /** Oldest iOS build (pubspec +N) allowed. 0 = no force-update. */
  MIN_IOS_BUILD_NUMBER: z.coerce.number().int().nonnegative().default(0),
  /** Oldest Android build allowed. 0 = no force-update. */
  MIN_ANDROID_BUILD_NUMBER: z.coerce.number().int().nonnegative().default(0),
  /** Opens TestFlight / store when the client is below the minimum. */
  IOS_UPDATE_URL: z.string().default("itms-beta://"),
  ANDROID_UPDATE_URL: z.string().default(""),
  // Optional AI for message drafts and photo reading (templates used when unset).
  // Prefer OpenAI, then Anthropic (Claude), then Gemini when several are set.
  OPENAI_API_KEY: z.string().optional().default(""),
  OPENAI_MODEL: z.string().optional().default("gpt-6.1-terra"),
  ANTHROPIC_API_KEY: z.string().optional().default(""),
  ANTHROPIC_MODEL: z.string().optional().default("claude-sonnet-5-5"),
  GEMINI_API_KEY: z.string().optional().default(""),
  GEMINI_MODEL: z.string().optional().default("gemini-3.8-flash"),
});

export const env = envSchema.parse(process.env);
export type Env = z.infer<typeof envSchema>;
