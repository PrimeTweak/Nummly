/* Makes a new generation of the photos asked for: the ones marked Redo on
 * the review page, then every photo made with an older engine. Nothing
 * reaches the app here; each new photo waits for the review page. Stopped
 * at any point, the next run carries on where it was. */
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

/* Asked for by name first, then the oldest engines' photos, doubtful ones
 * leading. A photo already waiting for review is left alone. */
function queue(ledger, manifest, corpus) {
  const known = new Set(corpus.map(function (r) { return r.id; }));
  const label = History.currentLabel();
  const asked = ledger.redo.filter(function (id) { return known.has(id) && manifest[id]; });
  const older = Object.keys(manifest)
    .filter(function (id) { return known.has(id) && asked.indexOf(id) < 0; })
    .filter(function (id) { return History.labelOf(manifest[id]) !== label; })
    .sort(function (a, b) { return flagged(manifest[b]) - flagged(manifest[a]); });
  return asked.concat(older).filter(function (id) { return !History.waiting(ledger, id); });
}

async function run() {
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

  const ledger = History.load();
  const ids = queue(ledger, manifest, corpus);
  console.log("");
  console.log("  Engine for new photos: " + History.currentLabel());
  console.log("  To remake: " + ids.length + " photo(s)" +
              (ledger.redo.length ? " — " + ledger.redo.length + " asked for on the review page" : ""));
  if (!ids.length) {
    console.log("  Nothing to remake.");
    return;
  }

  const mImage = ImageEngines.choose();
  const mVision = Vision.choose();
  if (mImage.name === "simulated" && !process.env.ACCEPT_SIMULATED) {
    console.log("");
    console.log("  STOPPED — Draw Things was not found. Open it, turn API Server on, run again.");
    process.exit(1);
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
    const p = { id: id, name: recipe.name, prompt: prompt.positive, negative: prompt.negative };
    console.log("  " + (i + 1) + "/" + ids.length + "  " + recipe.name);

    const shot = await Cycle.photograph(p, recipe, data, mImage, mVision);
    if (shot.error) {
      console.log("      not made — " + shot.error);
      continue;
    }
    attempts++;
    const record = History.update(function (fresh) {
      const reason = fresh.redo.indexOf(id) >= 0 ? "asked for" : "older engine";
      const g = History.addCandidate(fresh, id, {
        bytes: shot.img.bytes, verdict: shot.verdict, fingerprint: Images.fingerprint(recipe),
        engine: shot.img.engine, width: shot.img.width, height: shot.img.height
      }, reason);
      const added = History.records(fresh, id).find(function (r) { return r.generation === g; });
      if (added.status === "waiting") fresh.redo = fresh.redo.filter(function (r) { return r !== id; });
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
  if (made) console.log("  Double-click PHOTOS-REVIEW.command to compare and choose.");
}

if (require.main === module) {
  run().catch(function (e) { console.error("  Stopped: " + e.message); process.exit(1); });
}

module.exports = { queue: queue };
