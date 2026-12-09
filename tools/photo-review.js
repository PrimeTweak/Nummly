/* The photo review page, served on this Mac only: each new photo beside the
 * one in the app, to use or to keep; each photo the automatic check alone
 * put in the app, to confirm or redo; and every past generation to bring
 * back. No photo reaches the app without a choice made here. Done publishes
 * the choices and stops the page. */
"use strict";
const fs = require("fs");
const http = require("http");
const path = require("path");
const { execFileSync, spawn } = require("child_process");

const Images = require("../generation/images.js");
const History = require("../generation/photo-history.js");

const root = path.join(__dirname, "..");
const MANIFEST = path.join(root, "generation", "images", "manifest.json");
const read = (p) => JSON.parse(fs.readFileSync(path.join(root, p), "utf8"));

function loadCorpus() {
  let corpus = read("data/recipes.json");
  ["data/imported/imported-recipes.json", "data/generated/generated-recipes.json"].forEach(function (f) {
    try { corpus = corpus.concat(read(f)); } catch (e) { /* none yet */ }
  });
  return corpus;
}

const corpus = loadCorpus();
const byId = {};
corpus.forEach(function (r) { byId[r.id] = r; });
const data = { catalogue: read("data/ingredients.json") };
let changed = 0;
let confirmed = 0;

/* Read at every request: a photo run may be writing while the page is open. */
function readManifest() {
  return JSON.parse(fs.readFileSync(MANIFEST, "utf8"));
}

/* What the page shows of one generation: how it was made, and what the
 * publication rule says of it, so a doubt is read before the photo is. */
function view(id, record) {
  const recipe = byId[id];
  const rule = Images.publishable(Object.assign({ file: "x" }, record), recipe, data,
                                  { imagesFolder: false, approvedBeforeReview: new Set(["x"]) });
  return {
    generation: record.generation, status: record.status, reason: record.reason || null,
    label: record.label || History.FIRST_LABEL, at: record.at || null,
    model: record.model ? record.model.name : null, seed: record.seed === undefined ? null : record.seed,
    width: record.width || null, verification: record.verification || null,
    errors: record.errors || (rule.ok ? null : rule.errors),
    /* Doubts about what the photo shows come first; what every older photo
     * shares (no recorded model) is a note, so it does not bury them. */
    flags: rule.flags.filter(function (f) { return !/^approved by the automatic check|model was not recorded/.test(f); }),
    notes: rule.flags.filter(function (f) { return /model was not recorded/.test(f); }),
    human: Images.isHumanReview(record.reviewedBy),
    current: !!recipe && record.fingerprint === Images.fingerprint(recipe),
    url: "/history/" + encodeURIComponent(id) + "/" + record.generation
  };
}

function item(ledger, manifest, id) {
  const recipe = byId[id];
  const records = History.records(ledger, id).slice().sort(function (a, b) { return b.generation - a.generation; });
  const live = records.find(function (r) { return r.status === "live"; });
  return {
    id: id, name: recipe ? recipe.name : id, category: recipe ? recipe.category : "",
    live: live ? view(id, live) : null,
    waiting: (function () { const w = History.waiting(ledger, id); return w ? view(id, w) : null; })(),
    history: records.map(function (r) { return view(id, r); }),
    redo: ledger.redo.indexOf(id) >= 0,
    /* Photographed by PHOTOS-TRIAL, to compare models. */
    trial: records.some(function (r) { return r.reason === "trial"; }),
    older: !!manifest[id] && History.isOlder(manifest[id]),
    /* In the app on the word of the automatic check alone. */
    unconfirmed: !!manifest[id] && !Images.isHumanReview(manifest[id].reviewedBy)
  };
}

function state() {
  const ledger = History.load(), manifest = readManifest();
  const ids = Object.keys(ledger.recipes).filter(function (id) { return byId[id]; });
  const model = History.currentModel();
  return { label: History.currentLabel(), model: model && model.name ? model : null,
           changed: changed, confirmed: confirmed, folder: History.DIR,
           items: ids.map(function (id) { return item(ledger, manifest, id); }) };
}

/* One decision from the page, written at once: closing the window loses
 * nothing already chosen. */
function decide(body) {
  const id = String(body.id || "");
  const generation = Number(body.generation);
  if (!byId[id]) throw new Error("unknown recipe");
  const manifest = readManifest();
  return History.update(function (ledger) {
    apply(ledger, manifest, id, generation, body.action);
    return item(ledger, manifest, id);
  });
}

function apply(ledger, manifest, id, generation, action) {
  const record = History.records(ledger, id).find(function (r) { return r.generation === generation; });
  switch (action) {
    case "use":
    case "restore":
      if (!record) throw new Error("unknown generation");
      if (record.fingerprint !== Images.fingerprint(byId[id])) {
        throw new Error("this photo was made for other ingredients");
      }
      History.promote(ledger, manifest, id, generation);
      fs.writeFileSync(MANIFEST, JSON.stringify(manifest, null, 2) + "\n");
      changed++;
      break;
    case "confirm":
      if (!manifest[id] || manifest[id].fingerprint !== Images.fingerprint(byId[id])) {
        throw new Error("this photo was made for other ingredients: Redo instead");
      }
      if (History.confirm(ledger, manifest, id)) {
        fs.writeFileSync(MANIFEST, JSON.stringify(manifest, null, 2) + "\n");
        confirmed++;
      }
      break;
    case "keep":
      History.decline(ledger, id, generation);
      break;
    case "redo":
      History.requestRedo(ledger, id);
      break;
    case "unredo":
      ledger.redo = ledger.redo.filter(function (r) { return r !== id; });
      break;
    default:
      throw new Error("unknown action");
  }
}

function send(res, status, type, body) {
  res.writeHead(status, { "Content-Type": type, "Cache-Control": "no-store" });
  res.end(body);
}

function json(res, status, value) {
  send(res, status, "application/json; charset=utf-8", JSON.stringify(value));
}

function readBody(req) {
  return new Promise(function (resolve, reject) {
    let text = "";
    req.on("data", function (c) { text += c; if (text.length > 1e5) req.destroy(); });
    req.on("end", function () {
      try { resolve(text ? JSON.parse(text) : {}); } catch (e) { reject(e); }
    });
    req.on("error", reject);
  });
}

const server = http.createServer(async function (req, res) {
  try {
    const url = new URL(req.url, "http://localhost");
    if (req.method === "GET" && url.pathname === "/") {
      return send(res, 200, "text/html; charset=utf-8",
                  fs.readFileSync(path.join(__dirname, "photo-review.html")));
    }
    if (req.method === "GET" && url.pathname === "/api/state") return json(res, 200, state());

    /* Only a recipe id and a number reach the disk path: nothing else in
     * the history folder can be served. */
    const photo = url.pathname.match(/^\/history\/([a-z0-9-]+)\/(\d+)$/);
    if (req.method === "GET" && photo) {
      const file = History.fileOf(decodeURIComponent(photo[1]), Number(photo[2]));
      if (!fs.existsSync(file)) return send(res, 404, "text/plain", "not found");
      res.writeHead(200, { "Content-Type": "image/png", "Cache-Control": "max-age=3600" });
      return fs.createReadStream(file).pipe(res);
    }

    if (req.method === "POST" && url.pathname === "/api/decide") {
      return json(res, 200, decide(await readBody(req)));
    }
    if (req.method === "POST" && url.pathname === "/api/label") {
      const label = String((await readBody(req)).label || "").trim().slice(0, 60);
      if (!label) return json(res, 400, { error: "the engine needs a name" });
      History.setLabel(label);
      return json(res, 200, state());
    }
    if (req.method === "POST" && url.pathname === "/api/done") {
      let published = false;
      if (changed || confirmed) {
        execFileSync(process.execPath, [path.join(__dirname, "publish.js")], { stdio: "inherit" });
        published = true;
      }
      console.log(published
        ? "  " + changed + " photo(s) changed in the app, " + confirmed + " confirmed. What is left: push in GitHub Desktop."
        : "  No photo changed or confirmed: nothing to push.");
      json(res, 200, { published: published, changed: changed, confirmed: confirmed });
      setTimeout(function () { server.close(); process.exit(0); }, 300);
      return;
    }
    send(res, 404, "text/plain", "not found");
  } catch (e) {
    json(res, 400, { error: e.message });
  }
});

/* The photos in the app are copied into the history before the page opens,
 * so "In the app" and every past generation come from the same place. */
const archived = History.update(function (ledger) { return History.archiveLive(ledger, readManifest()); });
if (archived) console.log("  " + archived + " photo(s) copied to the history: " + History.DIR);

function listen(port, triesLeft) {
  server.once("error", function (e) {
    if (e.code === "EADDRINUSE" && triesLeft > 0) return listen(port + 1, triesLeft - 1);
    console.error("  The page could not start: " + e.message);
    process.exit(1);
  });
  server.listen(port, "127.0.0.1", function () {
    const address = "http://127.0.0.1:" + port;
    console.log("");
    console.log("  Photo review is open in your browser: " + address);
    console.log("  Press Done on the page when you are finished.");
    console.log("");
    if (process.platform === "darwin") spawn("open", [address], { stdio: "ignore", detached: true }).unref();
  });
}

listen(4810, 10);
