/* Every photo a recipe has had, numbered by generation, kept on the Mac
 * outside the repository: never pushed, never deployed. A new photo waits
 * there until it is accepted on the review page. */
"use strict";
const fs = require("fs");
const os = require("os");
const path = require("path");
const Images = require("./images.js");

const root = path.join(__dirname, "..");
const DIR = path.join(os.homedir(), "Documents", "Nummly photo history");
const LEDGER = path.join(DIR, "history.json");
const ENGINE_FILE = path.join(root, "generation", "photo-engine.json");

/* The engine of every photo made before engines were named. */
const FIRST_LABEL = "Draw Things";

function load() {
  try {
    const ledger = JSON.parse(fs.readFileSync(LEDGER, "utf8"));
    return { recipes: ledger.recipes || {}, redo: ledger.redo || [] };
  } catch (e) {
    return { recipes: {}, redo: [] };
  }
}

/* Written beside, then renamed: a run stopped mid-write leaves the old
 * ledger whole. */
function save(ledger) {
  fs.mkdirSync(DIR, { recursive: true });
  const tmp = LEDGER + ".tmp";
  fs.writeFileSync(tmp, JSON.stringify(ledger, null, 2) + "\n");
  fs.renameSync(tmp, LEDGER);
}

/* Read, changed and written in one step: a photo run and the review page
 * can be open together, and neither may undo what the other just wrote. */
function update(change) {
  const ledger = load();
  const result = change(ledger);
  save(ledger);
  return result;
}

function readEngineFile() {
  try { return JSON.parse(fs.readFileSync(ENGINE_FILE, "utf8")) || {}; }
  catch (e) { return {}; }
}

function writeEngineFile(change) {
  const value = Object.assign(readEngineFile(), change);
  fs.writeFileSync(ENGINE_FILE, JSON.stringify(value, null, 2) + "\n");
}

/* The engine new photos are made with, as typed on the review page. */
function currentLabel() {
  return readEngineFile().label || FIRST_LABEL;
}

function setLabel(label) {
  writeEngineFile({ label: label });
}

/* The image model of the last photo run: read from Draw Things, or typed
 * in PHOTOS.command when Draw Things does not say. { raw, source, id, name }. */
function currentModel() {
  const m = readEngineFile().model;
  return m && m.raw ? m : null;
}

function setModel(model) {
  writeEngineFile({ model: model });
}

/* A photo made with another model than the current one, or with one never
 * recorded: PHOTOS-REDO remakes it. With no model known yet, the label
 * typed on the review page decides, as before. */
function isOlder(entry) {
  if (!entry) return false;
  const current = currentModel();
  if (current && current.id) return !(entry.model && entry.model.id === current.id);
  return labelOf(entry) !== currentLabel();
}

function labelOf(entry) {
  return (entry && entry.label) || FIRST_LABEL;
}

function records(ledger, id) {
  return ledger.recipes[id] || (ledger.recipes[id] = []);
}

function nextGeneration(ledger, id, entry) {
  const known = records(ledger, id).map(function (r) { return r.generation; });
  return Math.max(0, (entry && entry.generation) || 0, ...known) + 1;
}

function fileOf(id, generation) {
  return path.join(DIR, id, "g" + generation + ".png");
}

/* Generation 1 keeps the name photos always had; later ones carry their
 * number, so every phone downloads them instead of keeping its copy. */
function liveName(id, fingerprint, generation) {
  return "images/" + id + "-" + fingerprint + (generation > 1 ? "-g" + generation : "") + ".png";
}

/* What a photo carries from the history to the manifest and back: how it
 * was made (model, seed, prompt, ingredients), who chose it, what the
 * vision saw. */
const CARRIED = ["origin", "fingerprint", "ingredients", "engine", "model", "seed", "prompt", "settings",
                 "width", "height", "reviewedBy", "reviewedAt", "verification"];

function copyEntry(entry) {
  const out = { label: labelOf(entry) };
  CARRIED.forEach(function (k) { if (entry[k] !== undefined) out[k] = entry[k]; });
  return out;
}

/* The photos in the app, copied in as their generation the first time
 * they are seen. Nothing in images/ is moved or changed. */
function archiveLive(ledger, manifest) {
  let added = 0;
  Object.keys(manifest).forEach(function (id) {
    const entry = manifest[id];
    if (!entry || !entry.file || !entry.reviewedBy) return;
    const source = path.join(root, entry.file);
    if (!fs.existsSync(source)) return;
    const generation = entry.generation || 1;
    const list = records(ledger, id);
    if (list.some(function (r) { return r.generation === generation; })) return;
    fs.mkdirSync(path.join(DIR, id), { recursive: true });
    fs.copyFileSync(source, fileOf(id, generation));
    list.push(Object.assign({ generation: generation, status: "live",
                              at: (entry.verification && entry.verification.at) || null },
                            copyEntry(entry)));
    added++;
  });
  return added;
}

/* Every new photo, for a recipe with a photo or without one. It waits for
 * the review page when the check passed; otherwise it is kept as failed,
 * with why. Nothing here reaches the app: only a person choosing it does. */
function addCandidate(ledger, id, made, reason) {
  const generation = nextGeneration(ledger, id);
  const v = made.verdict;
  /* The width rule the app's photos already follow. */
  const small = Images.validateEntry({ width: made.width }, null, false).errors
    .filter(function (e) { return /too small/.test(e); });
  const ok = v.ok && !small.length;
  /* A newer usable photo takes the place of one still waiting. */
  if (ok) {
    records(ledger, id).forEach(function (r) {
      if (r.status === "waiting") r.status = "superseded";
    });
  }
  fs.mkdirSync(path.join(DIR, id), { recursive: true });
  fs.writeFileSync(fileOf(id, generation), made.bytes);
  records(ledger, id).push({
    generation: generation, status: ok ? "waiting" : "failed", reason: reason,
    at: new Date().toISOString(), origin: made.origin || "ai",
    fingerprint: made.fingerprint, ingredients: made.ingredients,
    engine: made.engine, model: made.model, seed: made.seed, prompt: made.prompt,
    settings: made.settings,
    label: currentLabel(), width: made.width, height: made.height,
    reviewedBy: "automatic check (" + v.engine + ")",
    verification: { engine: v.engine, model: v.model, at: v.at, detected: v.detected,
                    recognized: v.recognized, expected: v.expected, warnings: v.warnings },
    errors: ok ? undefined : (v.errors || []).concat(small)
  });
  return generation;
}

function find(ledger, id, generation) {
  return records(ledger, id).find(function (r) { return r.generation === generation; });
}

/* Puts a generation in the app: a waiting one accepted, or a past one
 * brought back, by a person on the review page. The photo it replaces
 * stays in the history. */
function promote(ledger, manifest, id, generation) {
  const record = find(ledger, id, generation);
  if (!record) throw new Error("no generation " + generation + " for " + id);
  if (record.status === "failed") throw new Error("generation " + generation + " failed the check");
  const previous = manifest[id];
  /* The photo leaving images/ is in the history before anything is deleted. */
  if (previous) archiveLive(ledger, { [id]: previous });
  const file = liveName(id, record.fingerprint, generation);
  fs.copyFileSync(fileOf(id, generation), path.join(root, file));
  if (previous && previous.file && previous.file !== file) {
    const copies = Images.appFilesOf(previous.file);
    [previous.file, previous.file.replace(/^images\//, "images/thumbs/"), copies.image, copies.thumb].forEach(function (f) {
      try { fs.unlinkSync(path.join(root, f)); } catch (e) { /* already gone */ }
    });
  }
  records(ledger, id).forEach(function (r) {
    if (r.status === "live") r.status = "replaced";
  });
  record.status = "live";
  record.chosenAt = new Date().toISOString();
  record.reviewedBy = Images.HUMAN_REVIEW;
  record.reviewedAt = record.chosenAt;
  manifest[id] = Object.assign({ file: file, generation: generation }, copyEntry(record));
  ledger.redo = ledger.redo.filter(function (r) { return r !== id; });
}

/* A photo already in the app, approved by the automatic check alone, now
 * seen and kept by a person on the review page. */
function confirm(ledger, manifest, id) {
  const entry = manifest[id];
  if (!entry) throw new Error("no photo in the app for " + id);
  if (Images.isHumanReview(entry.reviewedBy)) return false;
  const at = new Date().toISOString();
  entry.reviewedBy = Images.HUMAN_REVIEW;
  entry.reviewedAt = at;
  archiveLive(ledger, { [id]: entry });
  records(ledger, id).forEach(function (r) {
    if (r.status === "live" && r.generation === (entry.generation || 1)) {
      r.reviewedBy = Images.HUMAN_REVIEW;
      r.reviewedAt = at;
    }
  });
  return true;
}

/* The photo in the app stays; the waiting one is set aside, kept. */
function decline(ledger, id, generation) {
  const record = find(ledger, id, generation);
  if (record && record.status === "waiting") record.status = "rejected";
}

/* Asks the next PHOTOS-REDO run for another photo of this recipe. */
function requestRedo(ledger, id) {
  records(ledger, id).forEach(function (r) {
    if (r.status === "waiting") r.status = "rejected";
  });
  if (ledger.redo.indexOf(id) < 0) ledger.redo.push(id);
}

function waiting(ledger, id) {
  return records(ledger, id).find(function (r) { return r.status === "waiting"; });
}

/* How many recipes have a new photo waiting: the end of a photo run
 * offers the review page when there is at least one. */
function waitingCount() {
  const ledger = load();
  return Object.keys(ledger.recipes).filter(function (id) { return waiting(ledger, id); }).length;
}

/* A recipe whose new ingredients already have a photo waiting, or one
 * turned down on the review page, is not photographed again. */
function settledFor(ledger, id, fingerprint) {
  return records(ledger, id).some(function (r) {
    return r.fingerprint === fingerprint && (r.status === "waiting" || r.status === "rejected");
  });
}

module.exports = {
  DIR: DIR, FIRST_LABEL: FIRST_LABEL,
  load: load, save: save, update: update, currentLabel: currentLabel, setLabel: setLabel, labelOf: labelOf,
  currentModel: currentModel, setModel: setModel, isOlder: isOlder,
  nextGeneration: nextGeneration, fileOf: fileOf, liveName: liveName,
  archiveLive: archiveLive, addCandidate: addCandidate,
  promote: promote, confirm: confirm, decline: decline, requestRedo: requestRedo,
  waiting: waiting, waitingCount: waitingCount, settledFor: settledFor, records: records
};
