#!/usr/bin/env bash
# Friend CRM Firebase setup checklist + optional service-account install.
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
Usage: $0 [/absolute/path/to/friendcrm-firebase-service-account.json]

Prints the founder Firebase checklist. With a path argument, copies (or
symlinks with --symlink) a newly downloaded Friend CRM service-account JSON
into services/api/secrets/firebase-service-account.json and prints .env lines.
Does not print key material.

Options:
  --symlink   Symlink instead of copy
  --check     Only print the checklist (default when no path given)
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
Friend CRM Firebase checklist
=============================
1. Create a NEW Firebase project named for Friend CRM (e.g. friendcrm)
2. Add Android app package: com.friendcrm.friend_crm
   → download google-services.json → apps/mobile/android/app/
3. Add iOS app bundle:      com.friendcrm.friendCrm
   → download GoogleService-Info.plist → apps/mobile/ios/Runner/
4. Cloud Messaging → Friend CRM iOS app → upload existing APNs .p8
   (same Key ID + Team ID from Apple Developer / App Store Connect)
5. Project settings → Service accounts → Generate new private key
   → save as: $TARGET
6. In services/api/.env set ONE of:
   FIREBASE_SERVICE_ACCOUNT_PATH=./secrets/firebase-service-account.json
   # or:
   # FIREBASE_PROJECT_ID=<friendcrm-project-id>
   # GOOGLE_APPLICATION_CREDENTIALS=./secrets/firebase-service-account.json
   # or FIREBASE_CLIENT_EMAIL + FIREBASE_PRIVATE_KEY (+ PROJECT_ID)
7. Restart API; GET /healthz should show push.mode = firebase
Full runbook: docs/firebase-setup.md
EOF
}

if [[ "$CHECK_ONLY" -eq 1 || -z "$SRC" ]]; then
  print_checklist
  if [[ -z "$SRC" ]]; then
    exit 0
  fi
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
echo "Add to $ENV_FILE:"
echo "  FIREBASE_SERVICE_ACCOUNT_PATH=./secrets/firebase-service-account.json"
echo
echo "Or path-alias style:"
echo "  FIREBASE_PROJECT_ID=<your-friendcrm-project-id>"
echo "  GOOGLE_APPLICATION_CREDENTIALS=./secrets/firebase-service-account.json"
echo
if [[ ! -f "$ENV_FILE" && -f "$ENV_EXAMPLE" ]]; then
  echo "Tip: cp $ENV_EXAMPLE $ENV_FILE"
fi
echo
print_checklist
