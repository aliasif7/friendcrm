import fs from "fs";
import path from "path";
import { env } from "../lib/env";
import { logger } from "../lib/logger";

type PushPayload = {
  title: string;
  body: string;
  data: Record<string, string>;
};

type ServiceAccountFields = {
  projectId: string;
  clientEmail: string;
  privateKey: string;
};

// firebase-admin v14 CJS `require("firebase-admin")` re-exports the /app surface
// (cert, initializeApp, getApps) — not the classic admin.credential / admin.messaging()
// namespaced API. Keep handles loose for NodeNext/CJS.
// eslint-disable-next-line @typescript-eslint/no-explicit-any
let firebaseAppApi: any = null;
// eslint-disable-next-line @typescript-eslint/no-explicit-any
let firebaseMessagingApi: any = null;
let firebaseReady = false;
let initAttempted = false;

/**
 * Credential resolution (first match wins):
 * 1. FIREBASE_SERVICE_ACCOUNT_JSON — full service-account JSON string
 * 2. FIREBASE_SERVICE_ACCOUNT_PATH — path to JSON file
 * 3. GOOGLE_APPLICATION_CREDENTIALS — path alias (common FCM layout)
 * 4. FIREBASE_PROJECT_ID + FIREBASE_CLIENT_EMAIL + FIREBASE_PRIVATE_KEY — inline
 */
export function resolveFirebaseCredentialSource():
  | { kind: "json"; raw: string }
  | { kind: "path"; path: string }
  | { kind: "inline"; fields: ServiceAccountFields }
  | null {
  if (env.FIREBASE_SERVICE_ACCOUNT_JSON.trim()) {
    return { kind: "json", raw: env.FIREBASE_SERVICE_ACCOUNT_JSON };
  }

  const pathCandidates = [
    env.FIREBASE_SERVICE_ACCOUNT_PATH,
    env.GOOGLE_APPLICATION_CREDENTIALS,
  ]
    .map((p) => p.trim())
    .filter(Boolean);

  for (const candidate of pathCandidates) {
    const abs = path.isAbsolute(candidate)
      ? candidate
      : path.resolve(process.cwd(), candidate);
    if (fs.existsSync(abs)) {
      return { kind: "path", path: abs };
    }
  }

  const projectId = env.FIREBASE_PROJECT_ID.trim();
  const clientEmail = env.FIREBASE_CLIENT_EMAIL.trim();
  const privateKey = env.FIREBASE_PRIVATE_KEY.trim();
  if (projectId && clientEmail && privateKey) {
    return {
      kind: "inline",
      fields: {
        projectId,
        clientEmail,
        privateKey: privateKey.replace(/\\n/g, "\n"),
      },
    };
  }

  return null;
}

function missingServiceAccountPaths(): string[] {
  return [env.FIREBASE_SERVICE_ACCOUNT_PATH, env.GOOGLE_APPLICATION_CREDENTIALS]
    .map((p) => p.trim())
    .filter(Boolean)
    .filter((candidate) => {
      const abs = path.isAbsolute(candidate)
        ? candidate
        : path.resolve(process.cwd(), candidate);
      return !fs.existsSync(abs);
    });
}

export function firebaseCredentialsConfigured(): boolean {
  return resolveFirebaseCredentialSource() !== null;
}

export function getPushMode(): "firebase" | "stubbed" {
  // Attempt init when credentials exist so /healthz reflects real FCM readiness
  // (not merely "JSON env var is non-empty").
  if (!firebaseCredentialsConfigured()) return "stubbed";
  return ensureFirebase() ? "firebase" : "stubbed";
}

function parseServiceAccountJson(raw: string): ServiceAccountFields {
  const parsed = JSON.parse(raw) as {
    project_id?: string;
    client_email?: string;
    private_key?: string;
  };
  if (!parsed.client_email || !parsed.private_key) {
    throw new Error("Service account JSON missing client_email or private_key");
  }
  return {
    projectId: parsed.project_id ?? env.FIREBASE_PROJECT_ID.trim() ?? "",
    clientEmail: parsed.client_email,
    privateKey: parsed.private_key,
  };
}

function ensureFirebase(): boolean {
  if (initAttempted) return firebaseReady;
  initAttempted = true;

  const source = resolveFirebaseCredentialSource();
  if (!source) {
    const missingPaths = missingServiceAccountPaths();
    if (missingPaths.length > 0) {
      logger.warn(
        { missingPaths },
        "Firebase service-account path set but file not found; push will be stubbed",
      );
    } else {
      logger.warn(
        "FCM not configured; push notifications will be stubbed. Set FIREBASE_SERVICE_ACCOUNT_PATH / _JSON, or GOOGLE_APPLICATION_CREDENTIALS / FIREBASE_CLIENT_EMAIL+FIREBASE_PRIVATE_KEY (+ FIREBASE_PROJECT_ID). See docs/firebase-setup.md.",
      );
    }
    return false;
  }

  try {
    // Prefer explicit modular entrypoints; fall back to package root (same shape on v14).
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    firebaseAppApi = require("firebase-admin/app");
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    firebaseMessagingApi = require("firebase-admin/messaging");

    let fields: ServiceAccountFields;
    if (source.kind === "json") {
      fields = parseServiceAccountJson(source.raw);
    } else if (source.kind === "path") {
      const raw = fs.readFileSync(source.path, "utf8");
      fields = parseServiceAccountJson(raw);
    } else {
      fields = source.fields;
    }

    const certFn =
      firebaseAppApi.cert ??
      firebaseAppApi.credential?.cert ??
      null;
    if (typeof certFn !== "function") {
      throw new Error("firebase-admin cert() unavailable on loaded app module");
    }

    const credential = certFn({
      projectId: fields.projectId || undefined,
      clientEmail: fields.clientEmail,
      privateKey: fields.privateKey,
    });

    const existingApps =
      typeof firebaseAppApi.getApps === "function"
        ? firebaseAppApi.getApps()
        : firebaseAppApi.apps ?? [];
    if (!existingApps.length) {
      firebaseAppApi.initializeApp({
        credential,
        ...(fields.projectId ? { projectId: fields.projectId } : {}),
      });
    }
    firebaseReady = true;
    logger.info(
      { projectId: fields.projectId || undefined, source: source.kind },
      "Firebase Admin initialized for FCM",
    );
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
      "Push notification stubbed (configure Firebase — see docs/firebase-setup.md)",
    );
    return "stubbed";
  }

  try {
    const messaging =
      typeof firebaseMessagingApi.getMessaging === "function"
        ? firebaseMessagingApi.getMessaging()
        : firebaseAppApi.messaging?.();
    if (!messaging || typeof messaging.sendEachForMulticast !== "function") {
      throw new Error("firebase-admin messaging API unavailable");
    }
    const result = await messaging.sendEachForMulticast({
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
