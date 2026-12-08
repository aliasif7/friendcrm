import fs from "fs";
import { env } from "../lib/env";
import { logger } from "../lib/logger";

type PushPayload = {
  title: string;
  body: string;
  data: Record<string, string>;
};

// firebase-admin default export typing is awkward under NodeNext/CJS; keep loose.
// eslint-disable-next-line @typescript-eslint/no-explicit-any
let admin: any = null;
let firebaseReady = false;
let initAttempted = false;

function ensureFirebase(): boolean {
  if (initAttempted) return firebaseReady;
  initAttempted = true;

  const hasPath = Boolean(env.FIREBASE_SERVICE_ACCOUNT_PATH);
  const hasJson = Boolean(env.FIREBASE_SERVICE_ACCOUNT_JSON);
  if (!hasPath && !hasJson) {
    logger.warn("FCM not configured; push notifications will be stubbed");
    return false;
  }

  try {
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    admin = require("firebase-admin");
    let credential;
    if (hasPath) {
      const raw = fs.readFileSync(env.FIREBASE_SERVICE_ACCOUNT_PATH, "utf8");
      credential = admin.credential.cert(JSON.parse(raw));
    } else {
      credential = admin.credential.cert(JSON.parse(env.FIREBASE_SERVICE_ACCOUNT_JSON));
    }
    if (!admin.apps.length) {
      admin.initializeApp({ credential });
    }
    firebaseReady = true;
    return true;
  } catch (err) {
    logger.error({ err }, "Failed to init Firebase Admin; push will be stubbed");
    return false;
  }
}

export async function sendPushToTokens(
  tokens: string[],
  payload: PushPayload,
): Promise<"sent" | "stubbed" | "failed"> {
  if (tokens.length === 0) return "stubbed";

  if (!ensureFirebase()) {
    logger.info(
      { tokens: tokens.length, title: payload.title, data: payload.data, note: "FCM_STUB" },
      "Push notification stubbed (set FIREBASE_SERVICE_ACCOUNT_PATH or FIREBASE_SERVICE_ACCOUNT_JSON)",
    );
    return "stubbed";
  }

  try {
    const result = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: { title: payload.title, body: payload.body },
      data: payload.data,
      android: { priority: "high" },
      apns: {
        payload: {
          aps: { sound: "default", "content-available": 1 },
        },
      },
    });
    if (result.failureCount === tokens.length) return "failed";
    return "sent";
  } catch (err) {
    logger.error({ err }, "FCM send failed");
    return "failed";
  }
}
