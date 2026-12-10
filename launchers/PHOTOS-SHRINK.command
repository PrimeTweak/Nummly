#!/bin/bash
# Rebuilds the app's copies of every photo (a JPEG and a thumbnail, made
# from the master PNG) and republishes. publish.js makes a missing copy
# itself; this is for starting over after emptying images/web/ or
# images/thumbs/.
cd "$(dirname "$0")/.."
echo ""
echo "  NUMMLY — THE APP'S PHOTO COPIES"
echo "  -------------------------------"
node tools/publish.js
echo ""
echo "  Done. In GitHub Desktop: images/web/, images/thumbs/ and dist/ modified."
echo "  Push them together."
echo ""
read -n 1 -p "  Press any key to close."
