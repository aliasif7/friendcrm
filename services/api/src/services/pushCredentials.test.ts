/**
 * Lightweight checks for Firebase credential resolution (path / JSON / aliases).
 * Run: npx tsx src/services/pushCredentials.test.ts
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

process.env.DATABASE_URL =
  process.env.DATABASE_URL ??
  "postgresql://friendcrm:friendcrm@localhost:5432/friendcrm?schema=public";
process.env.JWT_ACCESS_SECRET = process.env.JWT_ACCESS_SECRET ?? "test-access-secret-16";
process.env.JWT_REFRESH_SECRET = process.env.JWT_REFRESH_SECRET ?? "test-refresh-secret-16";

// Clear Firebase-related vars before importing env/push modules.
for (const key of [
  "FIREBASE_SERVICE_ACCOUNT_PATH",
  "FIREBASE_SERVICE_ACCOUNT_JSON",
  "FIREBASE_PROJECT_ID",
  "GOOGLE_APPLICATION_CREDENTIALS",
  "FIREBASE_CLIENT_EMAIL",
  "FIREBASE_PRIVATE_KEY",
]) {
  delete process.env[key];
}

async function main() {
  // Dynamic import after env is prepared.
  const { env } = await import("../lib/env");

  // Mutate parsed env object used by push resolver.
  env.FIREBASE_SERVICE_ACCOUNT_PATH = "";
  env.FIREBASE_SERVICE_ACCOUNT_JSON = "";
  env.FIREBASE_PROJECT_ID = "";
  env.GOOGLE_APPLICATION_CREDENTIALS = "";
  env.FIREBASE_CLIENT_EMAIL = "";
  env.FIREBASE_PRIVATE_KEY = "";

  const { resolveFirebaseCredentialSource, firebaseCredentialsConfigured } =
    await import("./push");

  assert.equal(resolveFirebaseCredentialSource(), null);
  assert.equal(firebaseCredentialsConfigured(), false);

  env.FIREBASE_PROJECT_ID = "demo-project";
  env.FIREBASE_CLIENT_EMAIL = "firebase-adminsdk@demo-project.iam.gserviceaccount.com";
  env.FIREBASE_PRIVATE_KEY = "-----BEGIN PRIVATE KEY-----\\nABC\\n-----END PRIVATE KEY-----\\n";
  const inline = resolveFirebaseCredentialSource();
  assert.ok(inline && inline.kind === "inline");
  assert.equal(inline.fields.projectId, "demo-project");
  assert.match(inline.fields.privateKey, /BEGIN PRIVATE KEY/);
  assert.doesNotMatch(inline.fields.privateKey, /\\n/);

  // Path alias (GOOGLE_APPLICATION_CREDENTIALS)
  env.FIREBASE_CLIENT_EMAIL = "";
  env.FIREBASE_PRIVATE_KEY = "";
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "friendcrm-fcm-"));
  const saPath = path.join(tmpDir, "firebase-service-account.json");
  fs.writeFileSync(
    saPath,
    JSON.stringify({
      project_id: "demo-project",
      client_email: "firebase-adminsdk@demo-project.iam.gserviceaccount.com",
      private_key: "-----BEGIN PRIVATE KEY-----\nABC\n-----END PRIVATE KEY-----\n",
    }),
  );
  env.GOOGLE_APPLICATION_CREDENTIALS = saPath;
  const fromGac = resolveFirebaseCredentialSource();
  assert.ok(fromGac && fromGac.kind === "path");
  assert.equal(fromGac.path, saPath);

  // FIREBASE_SERVICE_ACCOUNT_PATH wins over GOOGLE_APPLICATION_CREDENTIALS
  const saPath2 = path.join(tmpDir, "friendcrm-sa.json");
  fs.writeFileSync(saPath2, fs.readFileSync(saPath));
  env.FIREBASE_SERVICE_ACCOUNT_PATH = saPath2;
  const preferred = resolveFirebaseCredentialSource();
  assert.ok(preferred && preferred.kind === "path");
  assert.equal(preferred.path, saPath2);

  // JSON blob wins over paths
  env.FIREBASE_SERVICE_ACCOUNT_JSON = JSON.stringify({
    project_id: "from-json",
    client_email: "a@b.c",
    private_key: "k",
  });
  const fromJson = resolveFirebaseCredentialSource();
  assert.ok(fromJson && fromJson.kind === "json");

  fs.rmSync(tmpDir, { recursive: true, force: true });
  console.log("pushCredentials.test.ts: ok");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
