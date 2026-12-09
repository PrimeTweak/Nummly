/* Makes new photos for the recipes marked Redo on the review page, then for
 * photos made with another model than the one selected now, or with one
 * never recorded. Each waits for review; nothing reaches the app here, and a
 * stopped run resumes where it was. */
"use strict";
const fs = require("fs");
const path = require("path");

const Images = require("../generation/images.js");
const Vision = require("../generation/vision.js");
const ImageEngines = require("../generation/image-engines.js");
const History = require("../generation/photo-history.js");
const Cycle = require("./cycle.js");

const root = path.join(__dirname, "..");
const read = (p) => JSON.parse(fs.readFileSync(path.join(root, p), "utf8"));

/* A photo the vision had doubts about goes first. */
function flagged(entry) {
  const warnings = (entry && entry.verification && entry.verification.warnings) || [];
  return warnings.some(function (m) { return /^to review|look-alike/.test(m); });
}

/* Asked for by name first, then the photos of other models, doubtful ones
 * leading. A photo already waiting for review is left alone. */
function queue(ledger, manifest, corpus) {
  const known = new Set(corpus.map(function (r) { return r.id; }));
  /* Redo asked on the review page, for a recipe with a photo or one still
   * held back for lack of one. */
  const asked = ledger.redo.filter(function (id) { return known.has(id); });
  const older = Object.keys(manifest)
    .filter(function (id) { return known.has(id) && asked.indexOf(id) < 0; })
    .filter(function (id) { return History.isOlder(manifest[id]); })
    .sort(function (a, b) { return flagged(manifest[b]) - flagged(manifest[a]); });
  return asked.concat(older).filter(function (id) { return !History.waiting(ledger, id); });
}

/* The trial: the recipes of generation/photo-trial.json, photographed with
 * the model selected now whatever photo they have, to compare models on
 * the review page before the full run. */
function trialIds(corpus) {
  const known = new Set(corpus.map(function (r) { return r.id; }));
  return read("generation/photo-trial.json").recipes.filter(function (id) { return known.has(id); });
}

async function run() {
  const trial = process.argv.indexOf("--trial") >= 0;
  const data = {
    catalogue: read("data/ingredients.json"),
    substitutions: read("data/substitutions.json"),
    base: read("data/base.json")
  };
  let corpus = read("data/recipes.json");
  ["data/imported/imported-recipes.json", "data/generated/generated-recipes.json"].forEach(function (f) {
    try { corpus = corpus.concat(read(f)); } catch (e) { /* none yet */ }
  });
  const manifest = read("generation/images/manifest.json");
  const archived = History.update(function (ledger) { return History.archiveLive(ledger, manifest); });
  if (archived) console.log("  " + archived + " photo(s) copied to the history first: " + History.DIR);

  const mImage = ImageEngines.choose();
  const mVision = Vision.choose();
  if (mImage.name === "simulated" && !process.env.ACCEPT_SIMULATED) {
    console.log("");
    console.log("  STOPPED — Draw Things was not found. Open it, turn API Server on, run again.");
    process.exit(1);
  }
  /* Before the queue: which photos are "older" depends on the model
   * selected now. */
  const model = await Cycle.clearedModel(mImage);

  const ledger = History.load();
  const ids = trial ? trialIds(corpus) : queue(ledger, manifest, corpus);
  console.log("");
  if (trial) console.log("  Trial: " + ids.length + " recipes with " + model.name);
  else console.log("  To remake: " + ids.length + " photo(s)" +
                   (ledger.redo.length ? " — " + ledger.redo.length + " asked for on the review page" : ""));
  if (!ids.length) {
    console.log("  Nothing to remake.");
    return;
  }

  console.log("  image engine: " + mImage.name + " · vision check: " + mVision.name);
  console.log("");

  /* Past ten attempts, more than two thirds failing stops the run, as in
   * the cycle: something drifted. */
  let attempts = 0, failures = 0, made = 0;
  for (let i = 0; i < ids.length; i++) {
    if (attempts >= 10 && failures / attempts > 0.66) {
      console.log("");
      console.log("  STOPPED — " + failures + " of " + attempts + " failed the check. Something drifted.");
      break;
    }
    const id = ids[i];
    const recipe = corpus.find(function (r) { return r.id === id; });
    const prompt = Images.promptFor(recipe, data);
    const p = { id: id, name: recipe.name, prompt: prompt.positive, negative: prompt.negative,
                fingerprint: Images.fingerprint(recipe),
                generation: History.nextGeneration(History.load(), id, manifest[id]) };
    console.log("  " + (i + 1) + "/" + ids.length + "  " + recipe.name);

    const shot = await Cycle.photograph(p, recipe, data, mImage, mVision);
    if (shot.error) {
      console.log("      not made — " + shot.error);
      continue;
    }
    attempts++;
    const record = History.update(function (fresh) {
      const reason = trial ? "trial" : fresh.redo.indexOf(id) >= 0 ? "asked for" : "another model";
      const g = History.addCandidate(fresh, id, Cycle.candidate(shot, recipe, p), reason);
      const added = History.records(fresh, id).find(function (r) { return r.generation === g; });
      if (!trial && added.status === "waiting") fresh.redo = fresh.redo.filter(function (r) { return r !== id; });
      return added;
    });
    if (record.status === "waiting") {
      made++;
      console.log("      generation " + record.generation + " waits for your review");
    } else {
      failures++;
      console.log("      generation " + record.generation + " failed the check — " + record.errors[0]);
    }
  }

  console.log("");
  console.log("  " + made + " new photo(s) wait for your review.");
  if (trial) {
    console.log("  To compare models: select the next model in Draw Things and run");
    console.log("  PHOTOS-TRIAL.command again, then open the Trial tab of PHOTOS-REVIEW.command.");
  } else if (made) console.log("  Double-click PHOTOS-REVIEW.command to compare and choose.");
}

if (require.main === module) {
  run().catch(function (e) { console.error("  Stopped: " + e.message); process.exit(1); });
}

module.exports = { queue: queue, trialIds: trialIds };
