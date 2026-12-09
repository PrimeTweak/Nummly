/* The product pack on the server: Open Food Facts filtered on Canada and USDA
 * FoodData Central, one source per file. It answers a barcode the live lookup
 * cannot — not found, no ingredient list, or the read budget spent. */
"use strict";
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");
const readline = require("readline");
const { pipeline } = require("stream/promises");

/* Canada first: its records are the products sold here. */
const FILES = [["products-ca.jsonl.gz", "ca"], ["products-us.jsonl.gz", "us"]];

const NOTICES = {
  ca: "Data from Open Food Facts, ODbL licence (opendatacommons.org/licenses/odbl/1-0)",
  us: "Data from USDA FoodData Central (public domain)"
};

/* One key per product, as tools/build-product-pack.js writes them: digits
 * only, leading zeros stripped to thirteen, a UPC-A padded to an EAN-13. */
function normalise(code) {
  const digits = String(code || "").replace(/[^0-9]/g, "");
  if (digits.length < 8 || digits.length > 14) return null;
  let n = digits;
  while (n.length > 13 && n[0] === "0") n = n.slice(1);
  if (n.length === 12) n = "0" + n;
  return n;
}

/* Unpacks one file to plain JSONL in the work folder, once, and indexes it:
 * barcodes sorted, each with the byte offset and length of its line. */
async function indexFile(gzPath, workDir, source) {
  const plain = path.join(workDir, path.basename(gzPath).replace(/\.gz$/, ""));
  const gzStat = fs.statSync(gzPath);
  if (!fs.existsSync(plain) || fs.statSync(plain).mtimeMs < gzStat.mtimeMs) {
    const tmp = plain + "." + process.pid + ".tmp";
    await pipeline(fs.createReadStream(gzPath), zlib.createGunzip(), fs.createWriteStream(tmp));
    fs.renameSync(tmp, plain);
  }
  const codes = [], offsets = [], lengths = [];
  let at = 0;
  const reader = readline.createInterface({ input: fs.createReadStream(plain), crlfDelay: Infinity });
  for await (const line of reader) {
    const bytes = Buffer.byteLength(line, "utf8");
    /* Every line opens with {"c":"<code>" — read without parsing the record. */
    const m = line.startsWith('{"c":"') ? line.slice(6, line.indexOf('"', 6)) : null;
    if (m && /^\d{8,13}$/.test(m)) { codes.push(Number(m)); offsets.push(at); lengths.push(bytes); }
    at += bytes + 1;
  }
  const order = codes.map((_, i) => i).sort((a, b) => codes[a] - codes[b]);
  return {
    source: source,
    fd: fs.openSync(plain, "r"),
    codes: Float64Array.from(order, (i) => codes[i]),
    offsets: Float64Array.from(order, (i) => offsets[i]),
    lengths: Uint32Array.from(order, (i) => lengths[i])
  };
}

function search(index, code) {
  const key = Number(code);
  let lo = 0, hi = index.codes.length - 1;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    const v = index.codes[mid];
    if (v === key) return mid;
    if (v < key) lo = mid + 1; else hi = mid - 1;
  }
  return -1;
}

function readRecord(index, at) {
  const buf = Buffer.alloc(index.lengths[at]);
  fs.readSync(index.fd, buf, 0, buf.length, index.offsets[at]);
  try { return JSON.parse(buf.toString("utf8")); } catch (e) { return null; }
}

/* A pack over one folder. `ready` resolves once every file present is indexed;
 * a folder with no pack answers nothing, never an error. */
function create(packDir, workDir) {
  const indexes = [];
  let built = null;
  const ready = (async function () {
    if (!packDir || !fs.existsSync(packDir)) return;
    try { built = JSON.parse(fs.readFileSync(path.join(packDir, "manifest.json"), "utf8")).built || null; }
    catch (e) { built = null; }
    fs.mkdirSync(workDir, { recursive: true });
    for (const [name, source] of FILES) {
      const p = path.join(packDir, name);
      if (fs.existsSync(p)) indexes.push(await indexFile(p, workDir, source));
    }
  })().catch(function (e) { console.error("product pack not loaded: " + e.message); });

  /* The first record any form of the code finds, Canada before the US. */
  async function find(forms) {
    await ready;
    const keys = [...new Set((forms || []).map(normalise).filter(Boolean))];
    for (const index of indexes) {
      for (const k of keys) {
        const at = search(index, k);
        if (at === -1) continue;
        const r = readRecord(index, at);
        if (r && r.i) return { record: r, source: index.source };
      }
    }
    return null;
  }

  /* The record as GET /api/product answers it. */
  function payload(hit, raw) {
    const r = hit.record;
    return {
      code: r.c, scanned: raw, source: "pack-" + hit.source,
      name: r.n || null, brand: r.b || null, ingredientsText: r.i,
      allergenTags: r.a || [], traceTags: r.t || [], image: null,
      attribution: NOTICES[hit.source], asOf: built,
      notice: "The database's own allergen tags are indicative — Nummly re-derives everything from the ingredient list."
    };
  }

  return {
    ready: ready, find: find, payload: payload,
    size: function () { return indexes.reduce((s, i) => s + i.codes.length, 0); }
  };
}

module.exports = { create: create, normalise: normalise, NOTICES: NOTICES };
