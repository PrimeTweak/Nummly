/* Publishes the pool: a public catalogue, one body file per recipe, and the
 * safety tables. The server hands bodies only to the entitled. A recipe is
 * in the pool only once a person has chosen its photo: until then it is
 * held back, card and body. */

const fs = require("fs");
const AppPhotos = require("./app-photos.js");
const Images = require("../generation/images.js");
const path = require("path");
const root = path.join(__dirname, "..");
const read = (p) => JSON.parse(fs.readFileSync(path.join(root, p), "utf8"));
const Engine = require("../engine/engine.js");

const FAMILIES = ["milk", "egg", "peanut", "tree_nut", "wheat", "soy", "sesame",
                  "fish", "shellfish", "mustard", "sulphites"];

/* The public half of a recipe: everything but the ingredients and the steps. */
const PUBLIC = ["id", "name", "category", "servings", "minAgeMonths", "timeMinutes",
                "image", "thumb", "source"];

/* What the engine says for each allergen family on its own: as_is, adapted or
 * blocked. Computed here so a locked recipe can still show a true verdict. */
function matrix(recipe, data) {
  const out = {};
  FAMILIES.forEach(function (f) {
    try {
      const r = Engine.adaptRecipe(recipe, { allergens: [f], ageMonths: recipe.minAgeMonths || 6 }, data);
      out[f] = r.status;
    } catch (e) { out[f] = "not_adaptable"; }
  });
  return out;
}

function publish(options) {
  options = options || {};
  const pub = options.publishing || read("data/publishing.json");
  let corpus = options.corpus;
  if (!corpus) {
    corpus = read("data/recipes.json");
    try { corpus = corpus.concat(read("data/imported/imported-recipes.json")); } catch (e) {}
    try { corpus = corpus.concat(read("data/generated/generated-recipes.json")); } catch (e) {}
  }
  /* A recipe needs its photo to be published: a manifest that cannot be
   * read would hold every recipe back and empty the app. Stop instead. */
  let imageManifest = options.images;
  if (!imageManifest) {
    try { imageManifest = read("generation/images/manifest.json"); }
    catch (e) {
      throw new Error("generation/images/manifest.json cannot be read (" + e.message +
                      "): nothing is published, the app keeps what it has");
    }
  }

  const safety = {
    ingredients: read("data/ingredients.json"),
    substitutions: read("data/substitutions.json"),
    base: read("data/base.json"),
    lexicon: read("data/label-lexicon.json")
  };
  const data = { catalogue: safety.ingredients, substitutions: safety.substitutions, base: safety.base };

  const free = new Set(pub.free || []);
  const catalogue = [];
  const bodies = {};
  const unknownCategory = [];
  /* What the photo rule decided, recipe by recipe, said at the end. */
  const photos = { published: 0, flagged: [], refused: [], none: [], heldBack: [] };
  const before = options.approvedBeforeReview || Images.approvedBeforeReview(options.root);

  corpus.forEach(function (r) {
    if (r.category !== "Meal" && r.category !== "Snack") unknownCategory.push(r.id);
    const copy = JSON.parse(JSON.stringify(r));
    const img = imageManifest[r.id];
    /* One rule for every photo: chosen by a person, checked by the vision,
     * made by a cleared model, wide enough, true to these ingredients. */
    let verdict = img ? Images.publishable(img, r, data, { approvedBeforeReview: before,
                                                           imagesFolder: options.imagesFolder })
                      : null;
    /* What the phone downloads: a JPEG and a thumbnail made from the master
     * here, so every published photo ships with both. One that cannot be
     * made holds its recipe back, like any other refusal. */
    let files = null;
    if (verdict && verdict.ok) {
      files = options.imagesFolder === false ? Images.appFilesOf(img.file) : AppPhotos.make(root, img.file);
      if (files.error) verdict = { ok: false, errors: [files.error], flags: verdict.flags };
    }
    if (!img) photos.none.push(r.id);
    else if (!verdict.ok) photos.refused.push({ id: r.id, errors: verdict.errors });
    /* No approved photo, no recipe in the app: never a drawing in its place. */
    if (!verdict || !verdict.ok) {
      photos.heldBack.push(r.id);
      return;
    }
    if (verdict && verdict.ok) {
      photos.published++;
      if (verdict.flags.length) photos.flagged.push({ id: r.id, flags: verdict.flags });
      copy.image = files.image;
      copy.thumb = files.thumb;
    }
    const card = {};
    PUBLIC.forEach(function (k) { if (copy[k] !== undefined) card[k] = copy[k]; });
    card.free = free.has(r.id);
    card.allergens = Engine.allergensOf(r.ingredients, data.catalogue);
    card.adaptability = matrix(r, data);
    catalogue.push(card);
    bodies[r.id] = { id: r.id, ingredients: copy.ingredients, steps: copy.steps };
  });

  const counts = { Meal: 0, Snack: 0 };
  catalogue.forEach(function (c) { if (counts[c.category] !== undefined) counts[c.category]++; });
  /* A free recipe held back leaves the free list with it. */
  const inPool = new Set(catalogue.map(function (c) { return c.id; }));
  photos.freeHeldBack = Array.from(free).filter(function (id) { return !inPool.has(id); });

  return {
    manifest: {
      version: new Date().toISOString().slice(0, 10),
      rotationWeeks: pub.rotationWeeks || 16,
      counts: counts,
      target: pub.target || { Meal: 112, Snack: 112 },
      free: Array.from(free).filter(function (id) { return inPool.has(id); })
    },
    safety: safety,
    catalogue: catalogue,
    bodies: bodies,
    unknownCategory: unknownCategory,
    photos: photos,
    /* The app's copies of photos no longer published: deleted by writeDist. */
    leftovers: options.imagesFolder === false ? [] :
      AppPhotos.leftovers(root, [].concat.apply([], catalogue.map(function (c) { return [c.image, c.thumb]; })))
  };
}

/* The photo rule's decisions, for the person running the publication. */
function reportPhotos(photos) {
  if (!photos) return;
  console.log("  photos     " + photos.published + " recipes in the app with their photo" +
              (photos.flagged.length ? ", " + photos.flagged.length + " to confirm on the review page" : ""));
  if (!photos.heldBack.length) return;
  console.log("  HELD BACK  " + photos.heldBack.length + " recipe(s) stay out of the app until their photo is chosen:");
  photos.none.forEach(function (id) { console.log("    no photo yet   " + id); });
  photos.refused.forEach(function (p) {
    console.log("    photo refused  " + p.id + " — " + p.errors.join("; "));
  });
  if (photos.freeHeldBack && photos.freeHeldBack.length) {
    console.log("    free recipes among them, out of the free list too: " + photos.freeHeldBack.join(", "));
  }
  console.log("    PHOTOS.command makes the missing photos; PHOTOS-REVIEW.command to choose them.");
}

/* A publication that would take a fifth of the app's recipes away at once is
 * a mistake far more often than a choice: a lost photo, a broken manifest.
 * It stops, and names what would leave. NUMMLY_ALLOW_SHRINK=1 lets a wanted
 * one through. */
function shrinkProblem(before, after) {
  if (!before.length) return null;
  const kept = new Set(after);
  const leaving = before.filter(function (id) { return !kept.has(id); });
  if (leaving.length * 5 < before.length) return null;
  return leaving.length + " of the " + before.length + " recipes in the app would leave it at once (" +
         leaving.slice(0, 8).join(", ") + (leaving.length > 8 ? ", …" : "") + ")";
}

/* Writes dist/ for the server. A body whose recipe left the pool, or is held
 * back, leaves dist/ too, or it would stay downloadable by id. Shared by
 * every tool that publishes. */
function writeDist(r) {
  const dist = path.join(root, "dist");
  let before = [];
  try { before = JSON.parse(fs.readFileSync(path.join(dist, "catalogue.json"), "utf8")).map(function (c) { return c.id; }); }
  catch (e) { before = []; }
  const problem = shrinkProblem(before, r.catalogue.map(function (c) { return c.id; }));
  if (problem && !process.env.NUMMLY_ALLOW_SHRINK) {
    throw new Error("NOT PUBLISHED — " + problem + ". Nothing was written. " +
                    "If this is wanted, run again with NUMMLY_ALLOW_SHRINK=1.");
  }
  fs.rmSync(path.join(dist, "batches"), { recursive: true, force: true });
  fs.mkdirSync(path.join(dist, "recipes"), { recursive: true });
  fs.readdirSync(path.join(dist, "recipes")).forEach(function (f) {
    const id = f.replace(/\.json$/, "");
    if (/\.json$/.test(f) && !r.bodies[id]) fs.unlinkSync(path.join(dist, "recipes", f));
  });
  fs.writeFileSync(path.join(dist, "manifest.json"), JSON.stringify(r.manifest, null, 2) + "\n");
  fs.writeFileSync(path.join(dist, "safety.json"), JSON.stringify(r.safety) + "\n");
  fs.writeFileSync(path.join(dist, "catalogue.json"), JSON.stringify(r.catalogue) + "\n");
  Object.keys(r.bodies).forEach(function (id) {
    fs.writeFileSync(path.join(dist, "recipes", id + ".json"), JSON.stringify(r.bodies[id]) + "\n");
  });
  /* Only the app's copies go: the master PNGs in images/ are never touched. */
  (r.leftovers || []).forEach(function (f) {
    if (/^images\/(web|thumbs)\//.test(f)) fs.unlinkSync(path.join(root, f));
  });
}

if (require.main === module) {
  const r = publish();
  writeDist(r);
  console.log("Published — version " + r.manifest.version);
  console.log("  pool       " + r.manifest.counts.Meal + " meals, " + r.manifest.counts.Snack +
              " snacks   (target " + r.manifest.target.Meal + " + " + r.manifest.target.Snack + ")");
  console.log("  free       " + r.manifest.free.length + " recipes");
  console.log("  rotation   " + r.manifest.rotationWeeks + " weeks");
  reportPhotos(r.photos);
  if (r.unknownCategory.length) console.log("  WARNING — neither Meal nor Snack: " + r.unknownCategory.join(", "));
}

module.exports = { publish: publish, FAMILIES: FAMILIES, reportPhotos: reportPhotos, writeDist: writeDist,
                   shrinkProblem: shrinkProblem };
