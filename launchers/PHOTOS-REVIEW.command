#!/bin/bash
# Double-click this. It opens the photo review page in the browser: each new
# photo beside the one in the app, and every past generation. Done on the
# page publishes the choices.
cd "$(dirname "$0")/.."

echo ""
echo "  NUMMLY — PHOTO REVIEW"
echo "  ====================="

if ! command -v node > /dev/null 2>&1; then
  echo ""
  echo "  NODE IS NOT INSTALLED"
  echo ""
  echo "  Go to  nodejs.org  and take the green LTS button."
  echo "  Then close this window and double-click again."
  echo ""
  read -n 1 -p "  Press any key to close."
  exit 1
fi

node tools/photo-review.js

echo ""
read -n 1 -p "  Press any key to close."
