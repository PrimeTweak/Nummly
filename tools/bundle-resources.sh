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
# The Canadian product pack, cut in a hundred shards by the last two digits of
# the barcode: a scan with no connection reads one small file.
python3 - <<'PY'
import gzip, json, pathlib
src = pathlib.Path('data/pack/products-ca.jsonl.gz')
dest = pathlib.Path('ios/App/App/Bundled/pack-ca')
if src.exists():
    dest.mkdir(parents=True, exist_ok=True)
    shards = {}
    with gzip.open(src, 'rt', encoding='utf-8') as f:
        for line in f:
            r = json.loads(line)
            shards.setdefault(r['c'][-2:], {})[r['c']] = {'n': r.get('n'), 'b': r.get('b'), 'i': r['i']}
    for k, table in shards.items():
        (dest / (k + '.json')).write_text(json.dumps(table, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    m = json.load(open('data/pack/manifest.json', encoding='utf-8'))
    json.dump({'built': m.get('built'), 'notice': m.get('notices', {}).get('ca')},
              open(dest / 'manifest.json', 'w', encoding='utf-8'), ensure_ascii=False)
    print('offline pack:', sum(len(t) for t in shards.values()), 'products in', len(shards), 'shards')
else:
    print('offline pack: none in data/pack')
PY
ls "$R"
