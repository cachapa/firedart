#!/usr/bin/env bash
# Runs the test suite against the Firebase Auth and Firestore emulators.
# Requires Java 11+ and Node.js; firebase-tools is fetched through npx when it
# is not installed. Extra arguments are passed to `dart test`.
set -euo pipefail
cd "$(dirname "$0")/.."

firebase_cmd=(firebase)
command -v firebase >/dev/null || firebase_cmd=(npx --yes firebase-tools)

"${firebase_cmd[@]}" emulators:exec --only auth,firestore --project demo-firedart \
  "dart test $*"
