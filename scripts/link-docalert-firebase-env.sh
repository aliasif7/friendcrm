#!/usr/bin/env bash
# Link / document reuse of a DocAlert Firebase service-account JSON for Friend CRM.
# Never prints secret file contents.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
API_DIR="$ROOT/services/api"
SECRETS_DIR="$API_DIR/secrets"
TARGET="$SECRETS_DIR/firebase-service-account.json"
ENV_FILE="$API_DIR/.env"
ENV_EXAMPLE="$API_DIR/.env.example"

usage() {
  cat <<EOF
Usage: $0 [/absolute/path/to/docalert-firebase-service-account.json]

Copies (or symlinks with --symlink) a DocAlert service-account JSON into
  services/api/secrets/firebase-service-account.json
and prints the .env lines to add. Does not print key material.

Options:
  --symlink   Symlink instead of copy
  --check     Only print the manual checklist (no file args required)
  -h, --help  Show this help
EOF
}

SYMLINK=0
CHECK_ONLY=0
SRC=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --symlink) SYMLINK=1; shift ;;
    --check) CHECK_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      SRC="$1"
      shift
      ;;
  esac
done

print_checklist() {
  cat <<EOF
Friend CRM ← DocAlert Firebase checklist
========================================
1. Firebase Console (SAME project as DocAlert):
   - Add Android app package: com.friendcrm.friend_crm
   - Add iOS app bundle:      com.friendcrm.friendCrm
   - Download NEW google-services.json → apps/mobile/android/app/
   - Download NEW GoogleService-Info.plist → apps/mobile/ios/Runner/
   - Attach APNs key under the Friend CRM iOS app (Cloud Messaging)
2. Do NOT copy DocAlert client config files (wrong package/bundle).
3. Reuse DocAlert service account for the API (this script helps):
   Target path: $TARGET
4. In services/api/.env set ONE of:
   FIREBASE_SERVICE_ACCOUNT_PATH=./secrets/firebase-service-account.json
   # or DocAlert-compatible:
   # FIREBASE_PROJECT_ID=...
   # GOOGLE_APPLICATION_CREDENTIALS=./secrets/firebase-service-account.json
   # or FIREBASE_CLIENT_EMAIL + FIREBASE_PRIVATE_KEY (+ PROJECT_ID)
5. Restart API; GET /healthz should show push.mode = firebase
6. Full runbook: docs/firebase-setup.md
EOF
}

if [[ "$CHECK_ONLY" -eq 1 ]]; then
  print_checklist
  exit 0
fi

if [[ -z "$SRC" ]]; then
  usage >&2
  echo >&2
  print_checklist >&2
  exit 1
fi

if [[ ! -f "$SRC" ]]; then
  echo "Source file not found: $SRC" >&2
  exit 1
fi

# Basic shape check without dumping secrets
if ! python3 - "$SRC" <<'PY'
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    data = json.load(f)
missing = [k for k in ("client_email", "private_key", "project_id") if not data.get(k)]
if missing:
    print("Service account JSON missing keys:", ", ".join(missing), file=sys.stderr)
    sys.exit(2)
print("ok")
PY
then
  exit 2
fi

mkdir -p "$SECRETS_DIR"
# Keep an empty .gitkeep so the directory exists; secrets themselves are ignored
if [[ ! -f "$SECRETS_DIR/.gitkeep" ]]; then
  : > "$SECRETS_DIR/.gitkeep"
fi

if [[ -e "$TARGET" || -L "$TARGET" ]]; then
  echo "Refusing to overwrite existing: $TARGET" >&2
  echo "Remove it first if you intend to replace." >&2
  exit 3
fi

if [[ "$SYMLINK" -eq 1 ]]; then
  ln -s "$SRC" "$TARGET"
  echo "Symlinked service account → $TARGET"
else
  cp "$SRC" "$TARGET"
  chmod 600 "$TARGET" || true
  echo "Copied service account → $TARGET (mode 600 when supported)"
fi

echo
echo "Add to $ENV_FILE (Friend CRM native):"
echo "  FIREBASE_SERVICE_ACCOUNT_PATH=./secrets/firebase-service-account.json"
echo
echo "Or DocAlert-compatible aliases:"
echo "  FIREBASE_PROJECT_ID=<your-project-id>"
echo "  GOOGLE_APPLICATION_CREDENTIALS=./secrets/firebase-service-account.json"
echo
if [[ ! -f "$ENV_FILE" && -f "$ENV_EXAMPLE" ]]; then
  echo "Tip: cp $ENV_EXAMPLE $ENV_FILE"
fi
echo
print_checklist
