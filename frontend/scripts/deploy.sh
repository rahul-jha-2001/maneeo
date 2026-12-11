#!/usr/bin/env sh
# Deploy the website to Firebase Hosting (project maneeo-848b2).
#
#   sh scripts/deploy.sh            release build, then deploy to the live site
#   sh scripts/deploy.sh --preview  build (placeholders allowed), deploy to a
#                                   7-day preview URL that does not touch the live site
#
# Needs a Firebase login once: npx firebase-tools login
set -eu
cd "$(dirname "$0")/.."
FIREBASE="npx --yes firebase-tools@14"

if [ "${1:-}" = "--preview" ]; then
  sh scripts/build.sh
  $FIREBASE hosting:channel:deploy preview --expires 7d --project maneeo-848b2
else
  sh scripts/build.sh --release
  $FIREBASE deploy --only hosting --project maneeo-848b2
fi
