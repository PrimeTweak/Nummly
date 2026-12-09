/* A paywall in the client can be read around, so the server decides who
 * receives a paid recipe. The safety tables are never behind it. */
"use strict";

const Barcode = require("../engine/barcode.js");
const http = require("http");
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const Apple = require("./apple.js");
const AppleID = require("./apple-id.js");
const { TERMS_EN, PRIVACY_EN, TERMS_FR, PRIVACY_FR } = require("./legal-pages.js");
const Ratings = require("./ratings.js");
const Pack = require("./pack.js");

const root = path.join(__dirname, "..");
const dist = path.join(root, "dist");
const PORT = process.env.PORT || 8787;
/* Accounts, ratings and the product cache. In production DATA_DIR is a
 * persistent disk; elsewhere the files sit beside the server. */
const DATA_DIR = process.env.DATA_DIR || __dirname;
const ACCOUNTS_FILE = path.join(DATA_DIR, "accounts.json");
const GRACE_DAYS = 3;   /* access is not cut the second a payment fails */
/* A session token expires after thirty days. */
const TOKEN_TTL_MS = 30 * 24 * 3600 * 1000;

/* ---------- accounts, kept in one file ----------
 * accounts[id] = { id, createdAt, appleSubscription?, appleRefreshToken? } and
 * tokens[hash] = { account: id, issuedAt }; an id is "apple:" + Apple's user id. */
/* A missing file is an empty database; a file that cannot be read is an
 * error, never a reason to start over and overwrite every account. */
function readAccounts() {
  let text;
  try { text = fs.readFileSync(ACCOUNTS_FILE, "utf8"); }
  catch (e) { if (e.code === "ENOENT") return { accounts: {}, tokens: {} }; throw e; }
  const db = JSON.parse(text);
  if (!db || typeof db !== "object" || !db.accounts || !db.tokens) throw new Error("accounts.json is not an accounts file");
  return db;
}
/* Written to a sibling file and renamed over the original. */
function writeAccounts(db) {
  const tmp = ACCOUNTS_FILE + "." + process.pid + ".tmp";
  fs.writeFileSync(tmp, JSON.stringify(db, null, 2));
  fs.renameSync(tmp, ACCOUNTS_FILE);
}
/* Every change reads the file fresh and writes it back with no wait in
 * between, so a request that waited on Apple cannot overwrite another's. */
function updateAccounts(change) {
  const db = readAccounts();
  const result = change(db);
  writeAccounts(db);
  return result;
}
/* An account, its sessions and its ratings. True when there was one. */
function removeAccount(id) {
  Ratings.removeVoter(voterKey(id));
  return updateAccounts(function (db) {
    Object.keys(db.tokens).forEach(function (k) { if (db.tokens[k].account === id) delete db.tokens[k]; });
    const existed = !!db.accounts[id];
    delete db.accounts[id];
    return existed;
  });
}

/* Expired sessions go, and so does a notice Apple sent for a transaction no
 * account holds, a month after its period ended. Run at start and daily. */
const ORPHAN_KEEP_MS = 30 * 864e5;
function sweepAccounts(now) {
  const at = now || Date.now();
  return updateAccounts(function (db) {
    let removed = 0;
    Object.keys(db.tokens || {}).forEach(function (k) {
      if (at - (db.tokens[k].issuedAt || 0) > TOKEN_TTL_MS) { delete db.tokens[k]; removed++; }
    });
    Object.keys(db.appleOrphans || {}).forEach(function (k) {
      const o = db.appleOrphans[k];
      const end = new Date(o.periodEnd || o.at || 0).getTime();
      if (!(end + ORPHAN_KEEP_MS > at)) { delete db.appleOrphans[k]; removed++; }
    });
    return removed;
  });
}
/* Apple's refresh token is sealed with a key derived from the Sign in with
 * Apple key: a copy of accounts.json alone opens nothing. */
function tokenKey(r) {
  return Buffer.from(crypto.hkdfSync("sha256", String(r.privateKey), "nummly", "refresh-token", 32));
}
function sealToken(text, r) {
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv("aes-256-gcm", tokenKey(r), iv);
  const body = Buffer.concat([cipher.update(String(text), "utf8"), cipher.final()]);
  return "v1:" + Buffer.concat([iv, cipher.getAuthTag(), body]).toString("base64url");
}
/* A token stored before sealing existed is returned as it is. */
function openToken(stored, r) {
  if (String(stored).indexOf("v1:") !== 0) return stored;
  const raw = Buffer.from(String(stored).slice(3), "base64url");
  const decipher = crypto.createDecipheriv("aes-256-gcm", tokenKey(r), raw.subarray(0, 12));
  decipher.setAuthTag(raw.subarray(12, 28));
  return Buffer.concat([decipher.update(raw.subarray(28)), decipher.final()]).toString("utf8");
}

/* 254 characters is the most an address can be; anything longer is not
 * an address, it is a payload. */
function normaliseEmail(c) { return String(c || "").trim().toLowerCase().slice(0, 254); }
function newToken() { return crypto.randomBytes(24).toString("hex"); }
/* Stored hashed: a copy of accounts.json must not be a copy of every live
 * session. The token itself never rests on the server. */
function hashToken(token) { return crypto.createHash("sha256").update(String(token)).digest("hex"); }
/* Compares two secrets without revealing where they differ. */
function sameSecret(given, expected) {
  const left = crypto.createHash("sha256").update(String(given)).digest();
  const right = crypto.createHash("sha256").update(String(expected)).digest();
  return crypto.timingSafeEqual(left, right);
}
/* Ratings are keyed on this rather than the account: the file must not read
 * as a list of parents of allergic children. */
function voterKey(id) { return crypto.createHash("sha256").update("nummly:" + String(id)).digest("hex").slice(0, 32); }

/* ---------- product lookups: cache and budget ---------- */

/* Shared across every caller. Hits keep for thirty days, misses for a day.
 * Persisted beside accounts.json so a redeploy does not start cold. */
const CACHE_FILE = path.join(DATA_DIR, "product-cache.json");
/* Products found once, shipped in the repository, so a new server or an
 * empty disk does not start cold. */
const SEED_FILE = path.join(__dirname, "..", "data", "products-seen.json");

/* Open Food Facts asks for this line wherever its data is shown. Set again on
 * the way out of the cache, so an entry stored under an older shape has it. */
const OFF_ATTRIBUTION = "Data from Open Food Facts, ODbL licence (opendatacommons.org/licenses/odbl/1-0)";
function withAttribution(payload) {
  const out = Object.assign({}, payload, { attribution: OFF_ATTRIBUTION });
  delete out.assignment;
  return out;
}

const ProductCache = (function () {
  const HIT_TTL = 30 * 24 * 3600 * 1000, MISS_TTL = 24 * 3600 * 1000, MAX = 50000;
  let table = {};
  let seed = {};
  try { seed = JSON.parse(fs.readFileSync(SEED_FILE, "utf8")); } catch (e) { seed = {}; }
  try { table = JSON.parse(fs.readFileSync(CACHE_FILE, "utf8")); } catch (e) { table = {}; }
  let timer = null;
  function persist() {
    timer = null;
    try {
      const tmp = CACHE_FILE + "." + process.pid + ".tmp";
      fs.writeFileSync(tmp, JSON.stringify(table));
      fs.renameSync(tmp, CACHE_FILE);
    } catch (e) { /* the cache is a convenience; losing it costs a lookup */ }
  }
  /* Written within five seconds of a change, never on every scan. */
  function schedulePersist() { if (!timer) timer = setTimeout(persist, 5000).unref(); }
  return {
    get: function (code) {
      const e = table[code];
      /* The seed wins over a cached miss: a product found once does not
       * vanish because one later lookup came back empty. */
      if (seed[code]) return { hit: true, payload: seed[code] };
      if (e) {
        /* Found without its ingredient list counts as a miss: a contributor
         * can complete it any day. */
        const complete = e.hit && e.payload && e.payload.ingredientsText;
        if (Date.now() - e.at > (complete ? HIT_TTL : MISS_TTL)) { delete table[code]; }
        else return e;
      }
      return null;
    },
    set: function (code, entry) {
      entry.at = Date.now();
      table[code] = entry;
      if (Object.keys(table).length > MAX) table = {};
      schedulePersist();
    },
    /* Cancels the deferred write: a closed server never writes into a file
     * another instance has taken over. */
    close: function () { if (timer) { clearTimeout(timer); timer = null; } },
    /* Every product found since the seed, for the cycle to fold in. */
    _hits: function () {
      const out = {};
      Object.keys(table).forEach(function (k) { if (table[k].hit && !seed[k]) out[k] = table[k].payload; });
      return out;
    },
    /* For the tests, and for a rebuild after a change to the shape. */
    _reset: function () { table = {}; }
  };
})();

/* Uncached product lookups one address may start in a minute. */
const LOOKUPS_PER_CLIENT = 10;

/* A sliding minute, kept below Open Food Facts' fifteen per address. */
const OffBudget = (function () {
  const PER_MINUTE = Number(process.env.OFF_BUDGET_PER_MINUTE) || 12;
  let marks = [];
  function prune() {
    const cutoff = Date.now() - 60000;
    marks = marks.filter(function (t) { return t > cutoff; });
  }
  return {
    available: function () {
      prune();
      return marks.length < PER_MINUTE;
    },
    take: function () {
      prune();
      if (marks.length >= PER_MINUTE) return false;
      marks.push(Date.now());
      return true;
    },
    secondsUntilFree: function () {
      prune();
      if (marks.length < PER_MINUTE) return 0;
      return Math.max(1, Math.ceil((marks[0] + 60000 - Date.now()) / 1000));
    },
    _reset: function () { marks = []; }
  };
})();

function missing(raw, forms, via) {
  return {
    error: "product not found",
    scanned: raw,
    tried: forms,
    via: via,
    contribute: "https://world.openfoodfacts.org/cgi/product.pl?code=" + forms[0]
  };
}

/* ---------- entitlement ---------- */
/* "active" holds until the paid period ends, plus the days a late notice
 * from Apple can take: a missed EXPIRED notice cannot keep access open. */
function activeFrom(a) {
  if (!a) return false;
  const end = a.periodEnd ? new Date(a.periodEnd).getTime() : NaN;
  if (a.status === "active") return !Number.isFinite(end) || Date.now() < end + GRACE_DAYS * 864e5;
  if (a.status === "past_due" && Number.isFinite(end)) return Date.now() < end + GRACE_DAYS * 864e5;
  return false;
}
/* The App Store is the only subscription source. */
function subscriptionActive(account) {
  if (!account) return false;
  return activeFrom(account.appleSubscription);
}
/* Entitlement in the pool model: a free recipe goes to everyone, any other
 * body goes to a subscriber only. The catalogue itself is public. */
function canReadBody(card, account) {
  return !!(card && (card.free || subscriptionActive(account)));
}

/* ---------- reading the published content ---------- */
function loadManifest() {
  return JSON.parse(fs.readFileSync(path.join(dist, "manifest.json"), "utf8"));
}
let catalogueCache = null;
function loadCatalogue() {
  const p = path.join(dist, "catalogue.json");
  const stat = fs.statSync(p);
  if (!catalogueCache || catalogueCache.mtime !== stat.mtimeMs) {
    const list = JSON.parse(fs.readFileSync(p, "utf8"));
    /* No prototype: "__proto__" or "constructor" is not a recipe. */
    const byId = Object.create(null);
    list.forEach(function (c) { byId[c.id] = c; });
    catalogueCache = { mtime: stat.mtimeMs, list: list, byId: byId };
  }
  return catalogueCache;
}
function loadBody(id) {
  if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(id)) return null;
  try { return JSON.parse(fs.readFileSync(path.join(dist, "recipes", id + ".json"), "utf8")); }
  catch (e) { return null; }
}

/* ---------- HTTP ---------- */
function json(res, code, body) {
  const s = JSON.stringify(body);
  res.writeHead(code, {
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": Buffer.byteLength(s),
    "Cache-Control": "no-store"
  });
  res.end(s);
}
/* Sixty-four kilobytes is forty times the largest body any route here
 * expects. Without a ceiling, one request of a few gigabytes exhausts the
 * server's memory: the chunks are kept until the end of the stream. */
const MAX_BODY = 64 * 1024;

function rawBody(req) {
  return new Promise(function (res, rej) {
    const m = [];
    let total = 0;
    req.on("data", function (c) {
      total += c.length;
      if (total > MAX_BODY) {
        /* Stop reading, answer, then let the handler close the socket: a
         * destroy here would reset the connection before the 413 goes out. */
        req.pause();
        const e = new Error("body too large");
        e.status = 413;
        return rej(e);
      }
      m.push(c);
    });
    req.on("end", function () { res(Buffer.concat(m)); });
    req.on("error", rej);
  });
}
/* The JSON object a request carries. Anything else is the caller's error. */
async function jsonBody(req) {
  const raw = await rawBody(req);
  let value = null;
  try { value = JSON.parse(raw.toString("utf8")); } catch (e) { value = null; }
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    const e = new Error("invalid JSON");
    e.status = 400;
    throw e;
  }
  return value;
}
/* The caller's address: from the header the host names in CLIENT_IP_HEADER,
 * which a client cannot forge; otherwise the first X-Forwarded-For entry. */
function clientAddress(req, header) {
  const direct = req.socket.remoteAddress || "unknown";
  if (header) return String(req.headers[header] || "").split(",")[0].trim().slice(0, 64) || direct;
  const forwarded = String(req.headers["x-forwarded-for"] || "").split(",")[0].trim().slice(0, 64);
  return forwarded || direct;
}
/* A token is stored under its hash, with the account and the issue time.
 * Past its lifetime it is deleted on sight. */
function validToken(db, token) {
  const key = hashToken(token);
  const entry = db.tokens[key];
  if (!entry) return null;
  if (Date.now() - (entry.issuedAt || 0) > TOKEN_TTL_MS) {
    delete db.tokens[key];
    return null;
  }
  return entry.account;
}
/* A new session for an account, returned once and stored hashed. */
function openSession(db, id) {
  const token = newToken();
  db.tokens[hashToken(token)] = { account: id, issuedAt: Date.now() };
  return token;
}

/* The receipt is the key: a bearer with two dots is a signed Apple
 * transaction, verified up to Apple's root. */
function accountFromRequest(req, db, apple) {
  const auth = req.headers.authorization || "";
  const token = auth.replace(/^Bearer\s+/i, "").trim();
  if (!token) return null;
  if ((token.match(/\./g) || []).length === 2) return accountFromReceipt(token, apple, db);
  const id = validToken(db, token);
  return id ? db.accounts[id] || null : null;
}

function accountFromReceipt(jws, apple, db) {
  const v = Apple.verifyJWS(jws, apple);
  if (!v.ok) return null;
  const state = Apple.subscriptionFrom(v.payload, apple);
  if (!state.ok) return null;
  /* What the server heard since this receipt was signed wins: a refund or an
   * expiry Apple announced closes a receipt that still reads as active. */
  const known = knownSubscription(db, state.transaction);
  if (known && (known.signedAt || 0) >= (v.payload.signedDate || 0) && !activeFrom(known)) return null;
  return { id: null, fromReceipt: true,
           appleSubscription: { status: state.status, periodEnd: state.periodEnd } };
}

/* The latest state the server holds for a transaction: on the account that
 * holds it, or set aside when no account does yet. */
function knownSubscription(db, transaction) {
  if (!transaction || !db) return null;
  const holder = Object.keys(db.accounts || {}).find(function (id) {
    const a = db.accounts[id].appleSubscription;
    return a && a.transaction === transaction;
  });
  if (holder) return db.accounts[holder].appleSubscription;
  return (db.appleOrphans || {})[transaction] || null;
}

/* One lookup in flight per code: simultaneous scans of one product share a
 * single request. */
const inFlight = {};
function lookupProduct(ctx) {
  const key = Barcode.digits(ctx.url.searchParams.get("code")) || "";
  if (key && inFlight[key]) return inFlight[key];
  const p = lookupProductOnce(ctx).finally(function () { delete inFlight[key]; });
  if (key) inFlight[key] = p;
  return p;
}

async function lookupProductOnce(ctx) {
  /* GS1-aware: `digits` finds the GTIN inside a QR or Data Matrix payload,
   * or says there is none. */
  const raw = Barcode.digits(ctx.url.searchParams.get("code"));
  if (!raw) {
    return { status: 400, body: { error: "no barcode in this code",
                          scanned: String(ctx.url.searchParams.get("code") || "").slice(0, 80) } };
  }

  const forms = Barcode.forms(raw);
  if (!forms.length) return { status: 400, body: { error: "invalid barcode" } };

  /* The cache answers first, for everyone: Open Food Facts counts reads per
   * address, and this server is one address for every parent. */
  /* Keyed on the canonical form — the longest, which is the thirteen-digit
   * one — so a UPC-A and its EAN-13 twin share one entry. */
  const key = forms.reduce(function (a, b) { return b.length > a.length ? b : a; }, forms[0]);

  /* The pack answers what the live lookup cannot; it is local, so never
   * cached and never counted against the budget. */
  async function fromPack() {
    if (!ctx.pack) return null;
    const hit = await ctx.pack.find(forms);
    return hit ? { status: 200, body: ctx.pack.payload(hit, raw) } : null;
  }

  const known = ProductCache.get(key);
  if (known) {
    if (known.hit && known.payload && known.payload.ingredientsText) {
      return { status: 200, body: withAttribution(known.payload) };
    }
    const packed = await fromPack();
    if (packed) return packed;
    if (known.hit) return { status: 200, body: withAttribution(known.payload) };
    return { status: 404, body: missing(raw, forms, "cache") };
  }

  /* One caller cannot spend the shared budget alone: its uncached lookups
   * are counted per address. Answers from the cache are never limited. */
  if (!rateLimit("product:" + ctx.client, LOOKUPS_PER_CLIENT)) {
    return (await fromPack()) || { status: 429, body: { error: "too many requests", scanned: raw } };
  }

  /* The budget stays under Open Food Facts' limit: once it is spent, the
   * pack answers, or "try again shortly". */
  if (!OffBudget.available()) {
    const packed = await fromPack();
    if (packed) return packed;
    return { status: 503, body: {
    error: "product database unavailable",
    retryAfterSeconds: OffBudget.secondsUntilFree(),
    scanned: raw
    } };
  }

  const fields = "product_name,product_name_fr,product_name_en,brands,ingredients_text_fr," +
               "ingredients_text,ingredients_text_en,allergens_tags,traces_tags,image_small_url";
  const headers = {
    /* The fallback names a domain that resolves, so Open Food Facts has
     * someone to contact. */
    "User-Agent": process.env.OFF_USER_AGENT || "Nummly/1.0 (https://nummly-production.up.railway.app)"
  };

  /* Open Food Facts only, every form of the code, longest first. */
  const steps = forms.slice().sort(function (a, b) { return b.length - a.length; })
    .map(function (form) { return { host: "world.openfoodfacts.org", kind: "food", form: form }; });

  let unavailable = false;
  for (const step of steps) {
    if (!OffBudget.take()) { unavailable = true; break; }
    let r;
    try {
      r = await fetch("https://" + step.host + "/api/v2/product/" + step.form +
                      "?fields=" + fields, { headers: headers });
    } catch (e) { unavailable = true; continue; }

    /* "Limited" is not "not found": a refused request comes back as a 429,
     * a 503, or an HTML page. */
    const type = (r.headers.get("content-type") || "").toLowerCase();
    if (r.status === 429 || r.status >= 500 || type.indexOf("json") < 0) {
      unavailable = true;
      continue;
    }
    let d;
    try { d = await r.json(); } catch (e) { unavailable = true; continue; }
    if (!d || d.status !== 1 || !d.product) continue;

    const p = d.product;
    const payload = {
      code: step.form,
      scanned: raw,
      source: step.kind,
      name: p.product_name_fr || p.product_name || p.product_name_en || null,
      brand: p.brands || null,
      ingredientsText: p.ingredients_text_fr || p.ingredients_text || p.ingredients_text_en || null,
      allergenTags: p.allergens_tags || [],
      traceTags: p.traces_tags || [],
      image: p.image_small_url || null,
      attribution: OFF_ATTRIBUTION,
      notice: "The database's own allergen tags are indicative — Nummly " +
              "re-derives everything from the ingredient list."
    };
    ProductCache.set(key, { hit: true, payload: payload });
    /* Found without its ingredient list: the pack may hold one. */
    if (!payload.ingredientsText) return (await fromPack()) || { status: 200, body: payload };
    return { status: 200, body: payload };
  }

  /* A miss is remembered only when Open Food Facts answered; a refusal is
   * reported as such, unless the pack knows the product. */
  if (unavailable) {
    const packed = await fromPack();
    if (packed) return packed;
    return { status: 503, body: {
    error: "product database unavailable",
    retryAfterSeconds: OffBudget.secondsUntilFree(),
    scanned: raw
    } };
  }
  ProductCache.set(key, { hit: false });
  return (await fromPack()) || { status: 404, body: missing(raw, forms, "live") };

}

function legalPage(req, res, en, fr) {
  const lang = String(req.headers["accept-language"] || "");
  const page = /^\s*fr\b|,\s*fr\b/i.test(lang) && !/^\s*en\b/i.test(lang) ? fr : en;
  res.writeHead(200, { "Content-Type": "text/html; charset=utf-8",
                       "Cache-Control": "public, max-age=3600", "Vary": "Accept-Language",
                       /* The pages carry their own styles and nothing else. */
                       "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; " +
                         "frame-ancestors 'none'; base-uri 'none'; form-action 'none'" });
  res.end(page);
}

const routes = {
  /* Public: the pool's catalogue — every card, no body. */
  "GET /api/manifest": function (req, res, ctx) {
    const m = loadManifest();
    /* The address the legal pages show, for the app's Write to us; never the placeholder. */
    const contact = String(process.env.NUMMLY_CONTACT || "").trim();
    json(res, 200, {
      subscribed: subscriptionActive(ctx.account),
      rotationWeeks: m.rotationWeeks || 16,
      contact: /^[^\s@<>"]+@[^\s@<>"]+\.[^\s@<>"]+$/.test(contact) ? contact : null
    });
  },

  "GET /api/catalogue": function (req, res) {
    const c = loadCatalogue();
    json(res, 200, { catalogue: c.list });
  },

  /* Legal pages, public as Apple requires. /fr/... and /en/... are explicit;
   * the bare path follows Accept-Language, and Vary tells caches so. */
  "GET /terms": function (req, res) { legalPage(req, res, TERMS_EN, TERMS_FR); },
  "GET /privacy": function (req, res) { legalPage(req, res, PRIVACY_EN, PRIVACY_FR); },
  "GET /fr/terms": function (req, res) { legalPage(req, res, TERMS_FR, TERMS_FR); },
  "GET /fr/privacy": function (req, res) { legalPage(req, res, PRIVACY_FR, PRIVACY_FR); },
  "GET /en/terms": function (req, res) { legalPage(req, res, TERMS_EN, TERMS_EN); },
  "GET /en/privacy": function (req, res) { legalPage(req, res, PRIVACY_EN, PRIVACY_EN); },

  /* The safety tables: free, always, no account required. */
  "GET /api/safety": function (req, res) {
    const s = fs.readFileSync(path.join(dist, "safety.json"));
    res.writeHead(200, { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "public, max-age=3600" });
    res.end(s);
  },

  /* Bodies, by id. A free recipe goes to anyone; the rest to subscribers.
   * An id the caller is not entitled to answers 402 with the list, and no
   * other body leaves with it. */
  "GET /api/recipes": function (req, res, ctx) {
    const c = loadCatalogue();
    const ids = String(ctx.url.searchParams.get("ids") || "").split(",")
      .map(function (x) { return x.trim(); }).filter(Boolean).slice(0, 200);
    if (!ids.length) return json(res, 400, { error: "ids required" });
    const known = ids.filter(function (id) { return !!c.byId[id]; });
    const unknown = ids.filter(function (id) { return !c.byId[id]; });
    if (!known.length) return json(res, 404, { error: "no such recipe", recipes: unknown });
    const refused = known.filter(function (id) { return !canReadBody(c.byId[id], ctx.account); });
    if (refused.length) return json(res, 402, { error: "subscription required", recipes: refused });
    /* Only a catalogue id ever reaches the file system. */
    const out = [];
    known.forEach(function (id) {
      const body = loadBody(id);
      if (body) out.push(Object.assign({}, c.byId[id], body));
    });
    json(res, 200, { subscribed: subscriptionActive(ctx.account), recipes: out, unknown: unknown });
  },

  /* A rating, 1 to 5, or null to take it back. An account is required, so
   * one person votes once. */
  "POST /api/rating": async function (req, res, ctx) {
    if (!ctx.account || !ctx.account.id) return json(res, 401, { error: "sign-in required to rate" });
    /* Sixty a minute per account: authentication stops a stranger writing,
     * not a signed-in client looping. */
    if (!rateLimit(ctx.account.id)) {
      return json(res, 429, { error: "too many requests" });
    }
    const body = await jsonBody(req);
    if (typeof body.recipe !== "string" || !loadCatalogue().byId[body.recipe]) {
      return json(res, 400, { error: "unknown recipe" });
    }
    const r = body.rating === null
      ? Ratings.removeRating(body.recipe, voterKey(ctx.account.id))
      : Ratings.rate(body.recipe, voterKey(ctx.account.id), body.rating, body.ageMonths);
    if (!r.ok) return json(res, 400, { error: r.reason });
    json(res, 200, { ok: true, aggregate: r.aggregate });
  },

  /* Aggregates for a list of recipes, plus the account's own rating.
   * Other people's ratings are never exposed, only the totals. */
  "GET /api/ratings": function (req, res, ctx) {
    const ids = (ctx.url.searchParams.get("ids") || "").split(",").filter(Ratings.isRecipeId).slice(0, 200);
    if (!ids.length) return json(res, 200, {});
    json(res, 200, Ratings.aggregates(ids, ctx.account && ctx.account.id ? voterKey(ctx.account.id) : null));
  },

  /* The Top rated shelf: recipes come back on merit, even outside the
   * window, with their content so they can be opened. */
  "GET /api/top-rated": function (req, res, ctx) {
    const asked = Number(ctx.url.searchParams.get("limit"));
    const limit = asked > 0 ? Math.min(asked, Ratings.TOP) : Ratings.TOP;
    const ranked = Ratings.ranking(limit, ctx.url.searchParams.get("age"));
    if (!ranked.length) {
      return json(res, 200, { threshold: Ratings.MIN_VOTES, recipes: [],
        progress: Ratings.progress() });
    }
    const c = loadCatalogue();
    const out = [];
    ranked.forEach(function (r) {
      const card = c.byId[r.recipeId];
      if (!card) return;
      /* The card always; the body only where entitled. A ranked recipe a
       * free account cannot open still shows, locked, with its name. */
      const copy = JSON.parse(JSON.stringify(card));
      if (canReadBody(card, ctx.account)) {
        const body = loadBody(r.recipeId);
        if (body) Object.assign(copy, body);
      }
      copy.votes = r.votes;
      copy.average = r.average;
      if (ctx.account && ctx.account.id) copy.myRating = Ratings.ratingBy(r.recipeId, voterKey(ctx.account.id));
      out.push(copy);
    });
    json(res, 200, { threshold: Ratings.MIN_VOTES, recipes: out, progress: Ratings.progress() });
  },

  "GET /api/me": function (req, res, ctx) {
    if (!ctx.account) return json(res, 200, { signedIn: false, subscribed: false });
    json(res, 200, {
      signedIn: true, subscribed: subscriptionActive(ctx.account),
      appleSubscription: ctx.account.appleSubscription || null
    });
  },

  /* The app posts its signed StoreKit transaction. It is verified in full
   * before anything is granted; the client is never taken at its word. */
  "POST /api/apple/transaction": async function (req, res, ctx) {
    if (!ctx.account) return json(res, 401, { error: "sign-in required" });
    const body = await jsonBody(req);
    const v = Apple.verifyJWS(body.signedTransaction, ctx.apple);
    if (!v.ok) return json(res, 400, { error: "transaction refused", detail: v.reason });
    const state = Apple.subscriptionFrom(v.payload, ctx.apple);
    if (!state.ok) return json(res, 400, { error: "transaction refused", detail: state.reason });

    /* A receipt used as bearer has no account to link: it is its own proof. */
    if (ctx.account.fromReceipt) {
      return json(res, 200, { ok: true, subscribed: activeFrom(state), status: state.status });
    }

    const id = ctx.account.id;
    const out = updateAccounts(function (db) {
      if (!db.accounts[id]) return { status: 401, body: { error: "sign-in required" } };
      /* One Apple transaction cannot serve two accounts. */
      const owner = Object.keys(db.accounts).find(function (other) {
        const a = db.accounts[other].appleSubscription;
        return a && a.transaction === state.transaction && other !== id;
      });
      if (owner) return { status: 409, body: { error: "this transaction is already linked to another account" } };
      /* A notice Apple sent after this receipt was signed keeps its word. */
      const known = knownSubscription(db, state.transaction);
      const signedAt = v.payload.signedDate || 0;
      db.accounts[id].appleSubscription = known && (known.signedAt || 0) > signedAt
        ? Object.assign({ product: state.product, transaction: state.transaction,
                          environment: state.environment }, known)
        : { status: state.status, periodEnd: state.periodEnd, product: state.product,
            transaction: state.transaction, environment: state.environment,
            signedAt: signedAt, updatedAt: new Date().toISOString() };
      if (db.appleOrphans) delete db.appleOrphans[state.transaction];
      return { status: 200, body: { ok: true, subscribed: subscriptionActive(db.accounts[id]),
                                    status: db.accounts[id].appleSubscription.status } };
    });
    json(res, out.status, out.body);
  },

  /* App Store Server Notifications V2: renewals, refunds, expirations. The
   * signed notification is the source of truth, not the client. */
  "POST /api/webhook/apple": async function (req, res, ctx) {
    const body = await jsonBody(req);
    const n = Apple.readNotification(body.signedPayload, ctx.apple);
    if (!n.ok) return json(res, 400, { error: "notification refused", detail: n.reason });
    if (n.ignored) return json(res, 200, { ignored: n.ignored });

    const out = updateAccounts(function (db) {
      const known = knownSubscription(db, n.transaction);
      /* Apple may deliver notices out of order: an older one changes nothing. */
      if (known && (known.signedAt || 0) > n.signedAt) return { ok: true, stale: true };
      const holder = Object.keys(db.accounts).find(function (id) {
        const a = db.accounts[id].appleSubscription;
        return a && a.transaction === n.transaction;
      });
      /* No account holds this transaction yet: its state is kept aside. */
      if (!holder) {
        db.appleOrphans = db.appleOrphans || {};
        db.appleOrphans[n.transaction] = { status: n.status, periodEnd: n.periodEnd, signedAt: n.signedAt,
                                           at: new Date().toISOString() };
        return { ok: true, pendingLink: n.transaction };
      }
      db.accounts[holder].appleSubscription = {
        status: n.status, periodEnd: n.periodEnd, product: n.product,
        transaction: n.transaction, environment: n.environment, signedAt: n.signedAt,
        updatedAt: new Date().toISOString(), lastNotification: n.type
      };
      return { ok: true, status: n.status };
    });
    json(res, 200, out);
  },

  /* The products found since the seed, for the cycle to fold into the
   * repository. Behind the admin token, sent as a Bearer header. */
  "GET /api/products-seen": function (req, res, ctx) {
    const secret = process.env.ADMIN_TOKEN;
    const given = (req.headers.authorization || "").replace(/^Bearer\s+/i, "").trim();
    if (!secret || !sameSecret(given, secret)) return json(res, 404, { error: "not found" });
    json(res, 200, ProductCache._hits());
  },

  /* Product lookup by barcode, relayed to Open Food Facts and cached. */
  "GET /api/product": async function (req, res, ctx) {
    const r = await lookupProduct(ctx);
    json(res, r.status, r.body);
  },

  /* Sign-in by email alone, for local development: the token comes back in
   * the answer. Closed unless the instance was opened explicitly. */
  "POST /api/login": async function (req, res, ctx) {
    if (!ctx.insecureLogin) {
      return json(res, 503, { error: "sign-in is not available yet" });
    }
    /* Five attempts a minute per address: sign-in creates accounts, and an
     * unmetered route that creates records is a way to fill the disk. */
    if (!rateLimit("login:" + ctx.client, 5)) {
      return json(res, 429, { error: "too many attempts" });
    }
    const body = await jsonBody(req);
    const email = normaliseEmail(body.email);
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return json(res, 400, { error: "invalid email" });
    const out = updateAccounts(function (db) {
      if (!db.accounts[email]) db.accounts[email] = { id: email, createdAt: new Date().toISOString() };
      return { token: openSession(db, email), subscribed: subscriptionActive(db.accounts[email]) };
    });
    json(res, 200, out);
  },

  /* Sign in with Apple: the app sends the identity token, the nonce it drew,
   * and the one-time code that revocation needs later. */
  "POST /api/auth/apple": async function (req, res, ctx) {
    if (!rateLimit("signin:" + ctx.client, 10)) return json(res, 429, { error: "too many attempts" });
    const body = await jsonBody(req);
    let v;
    try {
      v = await AppleID.verifyIdentityToken(body.identityToken, body.nonce,
        { keyFor: ctx.appleId.keyFor, audience: Apple.BUNDLE_ID });
    } catch (e) {
      return json(res, 503, { error: "Apple's keys are unreachable, try again shortly" });
    }
    if (!v.ok) return json(res, 401, { error: "sign-in refused", detail: v.reason });

    const id = "apple:" + v.subject;
    const r = ctx.appleId.revocation;
    let refresh = null;
    if (r && typeof body.authorizationCode === "string" && body.authorizationCode) {
      try { refresh = await AppleID.refreshTokenFor(body.authorizationCode, r, ctx.appleId.post); }
      catch (e) { /* the account opens anyway; only revocation is lost */ }
    }
    const out = updateAccounts(function (db) {
      if (!db.accounts[id]) db.accounts[id] = { id: id, createdAt: new Date().toISOString() };
      if (refresh) db.accounts[id].appleRefreshToken = sealToken(refresh, r);
      return { token: openSession(db, id), subscribed: subscriptionActive(db.accounts[id]) };
    });
    json(res, 200, out);
  },

  /* Deletes the account, its sessions and its ratings, and tells Apple to
   * forget the sign-in when the server holds a key for that. */
  "DELETE /api/account": async function (req, res, ctx) {
    if (!ctx.account || !ctx.account.id) return json(res, 401, { error: "sign-in required" });
    const id = ctx.account.id;
    const r = ctx.appleId.revocation;
    if (r && ctx.account.appleRefreshToken) {
      try { await AppleID.revoke(openToken(ctx.account.appleRefreshToken, r), r, ctx.appleId.post); }
      catch (e) { /* the data goes regardless */ }
    }
    removeAccount(id);
    json(res, 200, { ok: true });
  },

  /* Sign in with Apple's server-to-server notices. A user who stops using
   * Sign in with Apple with Nummly, or deletes their Apple Account, loses the
   * account here as if they had deleted it in the app. */
  "POST /api/webhook/apple-id": async function (req, res, ctx) {
    const body = await jsonBody(req);
    let v;
    try {
      v = await AppleID.verifyNotification(body.payload, { keyFor: ctx.appleId.keyFor, audience: Apple.BUNDLE_ID });
    } catch (e) {
      return json(res, 503, { error: "Apple's keys are unreachable, try again shortly" });
    }
    if (!v.ok) return json(res, 400, { error: "notification refused", detail: v.reason });
    if (["consent-revoked", "account-delete", "account-deleted"].indexOf(v.type) === -1) {
      return json(res, 200, { ignored: v.type });
    }
    json(res, 200, { ok: true, removed: removeAccount("apple:" + v.subject) });
  },

  "POST /api/logout": async function (req, res, ctx) {
    const auth = (req.headers.authorization || "").replace(/^Bearer\s+/i, "").trim();
    const key = auth ? hashToken(auth) : "";
    if (key && ctx.db.tokens[key]) updateAccounts(function (db) { delete db.tokens[key]; });
    json(res, 200, { ok: true });
  }
};

/* Photos live on the server, not in the app: batches rotate, and the
 * client caches them on the device, pruning when a batch leaves the window. */
const TYPES = { ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8",
                ".json": "application/json; charset=utf-8", ".css": "text/css; charset=utf-8",
                ".webp": "image/webp", ".png": "image/png", ".jpg": "image/jpeg", ".svg": "image/svg+xml" };

/* A minute of recent calls per key, nothing persisted. */
const recentCalls = new Map();
function rateLimit(key, perMinute) {
  const max = perMinute || 60;
  const now = Date.now();
  const seen = (recentCalls.get(key) || []).filter(function (t) {
    return now - t < 60000;
  });
  if (seen.length >= max) { recentCalls.set(key, seen); return false; }
  seen.push(now);
  recentCalls.set(key, seen);
  /* Bounded: without this the map grows one entry per account, forever. */
  if (recentCalls.size > 5000) {
    for (const k of recentCalls.keys()) { recentCalls.delete(k); if (recentCalls.size <= 4000) break; }
  }
  return true;
}

const ALLOWED_IMAGE_EXT = [".png", ".webp", ".jpg", ".jpeg"];

function serveStatic(res, pathname) {
  let rel = pathname;
  if (rel === "/" || rel === "") rel = "/index.html";

  /* Recipe photos: the file name carries the ingredient fingerprint, so an
   * image never changes under the same name and the cache is immutable. */
  if (rel.indexOf("/images/") === 0) {
    const ext = path.extname(rel).toLowerCase();
    if (ALLOWED_IMAGE_EXT.indexOf(ext) === -1 || rel.indexOf("\0") !== -1) { res.writeHead(404); return res.end(); }
    const target = path.normalize(path.join(root, rel));
    if (target.indexOf(path.join(root, "images") + path.sep) !== 0) { res.writeHead(403); return res.end(); }
    return fs.readFile(target, function (err, data) {
      if (err) { res.writeHead(404); return res.end(); }
      res.writeHead(200, { "Content-Type": TYPES[ext] || "application/octet-stream",
                           "Cache-Control": "public, max-age=31536000, immutable" });
      res.end(data);
    });
  }

  /* Nothing else is served: the repository is not a document root. */
  if (rel === "/" || rel === "/index.html") {
    res.writeHead(200, { "Content-Type": "text/plain; charset=utf-8" });
    return res.end("Nummly");
  }
  res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
  res.end("not found");
}

/* Answers a failed request once. Only the caller's own mistakes are named;
 * anything else is logged here and answered without detail. */
function fail(req, res, err) {
  if (res.headersSent) return;
  if (err && (err.status === 400 || err.status === 413)) {
    json(res, err.status, { error: err.message });
    /* The socket is closed once the 413 has gone out, not before. */
    if (err.status === 413) res.on("finish", function () { req.destroy(); });
    return;
  }
  console.error("request failed: " + req.method + " " + String(req.url).split("?")[0], err);
  json(res, 500, { error: "internal error" });
}

/* Every API read an address may make in a minute: far above what a phone
 * syncing needs, far below what a scraper wants. Photos are not counted. */
const READS_PER_MINUTE = 300;
/* Every other API call an address may make in a minute: sign-ins, ratings,
 * purchases, Apple's notices. Far above a person; below a loop. */
const WRITES_PER_MINUTE = 120;

async function handle(req, res, settings) {
  res.setHeader("X-Content-Type-Options", "nosniff");
  res.setHeader("Strict-Transport-Security", "max-age=31536000");
  res.setHeader("Referrer-Policy", "no-referrer");
  res.setHeader("Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'");
  let url, pathname;
  try {
    url = new URL(req.url, "http://x");
    pathname = decodeURIComponent(url.pathname);
  } catch (e) { return json(res, 400, { error: "bad request" }); }
  if (req.method === "OPTIONS") { res.writeHead(204); return res.end(); }
  /* HEAD is GET without a body: Node drops the body of a HEAD answer. */
  const method = req.method === "HEAD" ? "GET" : req.method;
  const route = routes[method + " " + url.pathname];
  if (!route) return serveStatic(res, pathname);
  const client = clientAddress(req, settings.clientIPHeader);
  if (url.pathname.indexOf("/api/") === 0) {
    const reading = method === "GET";
    if (!rateLimit((reading ? "read:" : "write:") + client, reading ? READS_PER_MINUTE : WRITES_PER_MINUTE)) {
      return json(res, 429, { error: "too many requests" });
    }
  }
  const db = readAccounts();
  await route(req, res, {
    db: db, url: url, client: client,
    account: accountFromRequest(req, db, settings.apple),
    apple: settings.apple, appleId: settings.appleId, insecureLogin: settings.insecureLogin,
    pack: settings.pack
  });
}

/* data/pack, unpacked once into DATA_DIR/pack. */
let sharedPack = null;
function defaultPack() {
  if (!sharedPack) {
    sharedPack = Pack.create(process.env.PACK_DIR || path.join(root, "data", "pack"), path.join(DATA_DIR, "pack"));
  }
  return sharedPack;
}

/* Options are read once, here, so a test can open sign-in or trust its own
 * signing root on one instance without touching another beside it. */
function createServer(options) {
  options = options || {};
  const appleId = options.appleId || {};
  const settings = {
    appleId: {
      keyFor: appleId.keyFor || AppleID.keyStore(AppleID.downloadKeys),
      revocation: "revocation" in appleId ? appleId.revocation
        : AppleID.revocationSettings(process.env, Apple.BUNDLE_ID),
      post: appleId.post || AppleID.postForm
    },
    insecureLogin: "allowInsecureLogin" in options
      ? !!options.allowInsecureLogin
      : process.env.ALLOW_INSECURE_LOGIN === "1",
    apple: options.apple || {},
    clientIPHeader: String(("clientIPHeader" in options ? options.clientIPHeader
      : process.env.CLIENT_IP_HEADER) || "").trim().toLowerCase(),
    /* The product pack: given by a test, or the repository's own when the
     * server runs for real. */
    pack: "pack" in options ? options.pack : (require.main === module ? defaultPack() : null)
  };
  const server = http.createServer(function (req, res) {
    req.on("error", function () { /* aborted by rawBody; the 413 answers */ });
    handle(req, res, settings).catch(function (err) { fail(req, res, err); });
  });
  server.on("close", function () { ProductCache.close(); });
  return server;
}

if (require.main === module) {
  if (process.env.NODE_ENV === "production" && !process.env.DATA_DIR) {
    console.error("DATA_DIR must point to a persistent disk in production. The server did not start.");
    process.exit(1);
  }
  /* Sign-in by e-mail alone is for a developer's own machine, never a live service. */
  if (process.env.NODE_ENV === "production" && process.env.ALLOW_INSECURE_LOGIN === "1") {
    console.error("ALLOW_INSECURE_LOGIN is set in production. The server did not start.");
    process.exit(1);
  }
  try { readAccounts(); Ratings.verify(); }
  catch (e) {
    console.error("A data file in DATA_DIR cannot be read (" + e.message + "). The server did not start, so nothing was overwritten.");
    process.exit(1);
  }
  sweepAccounts();
  setInterval(sweepAccounts, 864e5).unref();
  createServer().listen(PORT, function () {
    console.log("Nummly server listening on http://localhost:" + PORT);
  });
}

module.exports = { createServer: createServer, canReadBody: canReadBody,
                   subscriptionActive: subscriptionActive, routes: routes,
                   /* Exposed for the tests only. */
                   _ProductCache: ProductCache, _OffBudget: OffBudget,
                   _MAX_BODY: MAX_BODY, _TOKEN_TTL_MS: TOKEN_TTL_MS, _sweepAccounts: sweepAccounts,
                   _WRITES_PER_MINUTE: WRITES_PER_MINUTE,
                   _hashToken: hashToken };
