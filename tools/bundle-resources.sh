#!/bin/sh
# Copies the engine, the safety tables, the catalogue and the free recipe bodies into the app, so
# it works offline from the first launch. Only free bodies go in, since anyone can unzip an IPA; a
# sideloaded test build passes --all-bodies for its test pass.  sh tools/bundle-resources.sh [--all-bodies]
set -e
cd "$(dirname "$0")/.."

R=ios/App/App/Bundled
rm -rf "$R"; mkdir -p "$R/recipes"
cp engine/engine.js engine/native-bridge.js "$R/"
cp data/ingredients.json data/substitutions.json data/base.json "$R/"
cp data/label-lexicon.json data/step-verbs.json "$R/"
cp dist/catalogue.json "$R/"
ALL_BODIES="${1:-}" python3 - <<'PY'
import json, os, shutil, pathlib
every = os.environ['ALL_BODIES'] == '--all-bodies'
m = json.load(open('dist/manifest.json'))
ids = [c['id'] for c in json.load(open('dist/catalogue.json'))] if every else m['free']
dest = pathlib.Path('ios/App/App/Bundled/recipes')
for rid in sorted(ids):
    src = pathlib.Path('dist/recipes') / (rid + '.json')
    if src.exists():
        shutil.copy(src, dest / src.name)
print('bundled bodies:', len(list(dest.glob('*.json'))), 'of', len(ids), '(every one)' if every else '(free)')
PY
ls -R "$R"
