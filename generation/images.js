/* Builds the photo prompt for a recipe and checks the photo manifest. The
 * prompt is in English, the language image models are trained on. */
"use strict";
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const ImageModels = require("./image-models.js");
const root = path.join(__dirname, "..");
const read = (p) => JSON.parse(fs.readFileSync(path.join(root, p), "utf8"));

/* The display needs 1320 px on an iPhone Pro Max and crops before it
 * fills: anything narrower is upscaled on screen. */
const MIN_WIDTH = 1320;

/* Past this the style, the last clause, is what a model drops
 * (docs/PROMPT-CONVENTION.md). tools/check-prompts.js holds every recipe to it. */
const PROMPT_LIMIT = 500;

/* Where the dish sits and what blurs behind it: a family home, warm and
 * lived-in. Marble, stone, concrete and steel read as a show kitchen, and the
 * 2026-12 trial drew exactly that from them. No vessel here: the
 * presentation carries it. */
const SURFACES = [
  "on a wooden family table, a cosy kitchen blurred behind",
  "on a butcher-block counter, a lived-in kitchen blurred behind",
  "on a light wood table, a linen napkin, a dining nook blurred behind",
  "on a pine table, a tea towel, a homey kitchen blurred behind"
];

/* Short, and without light (MOMENTS carries it): the prompt stays under
 * 500 characters, past which the style is what the model drops.
 * Semi-professional: styled and well lit, in a home rather than a studio.
 * "Candid home photo, handheld" came out as a phone snapshot. */
const STYLE = [
  "warm, inviting home-style food photo",
  "85mm, shallow focus"
].join(", ");

/* Nothing the recipe does not hold: the trial models added seeds, flaked
 * nuts, syrup, a glass of milk and a pear, and the vision read the seeds as
 * sesame. Stated without naming them: a named food is a drawn food. */
const NOTHING_ADDED = "no garnish or toppings, no other food";

/* One named imperfection per recipe, so the photo looks taken, not styled.
 * A piece broken open also shows the crumb. */
const IMPERFECTIONS = [
  "one broken open so the crumb shows",
  "one cut in half, the inside facing the camera",
  "crumbs beside it",
  "uneven browning across the top",
  "a spoon left beside it",
  /* Sideways only: the hero's title covers the lower third. */
  "the dish a little to one side"
];
/* For a soup, a smoothie or a bowl: "uneven browning across the top" and
 * "one cut in half" mean nothing there. */
const SPOONED_IMPERFECTIONS = [
  "a spoon left beside it",
  "the dish a little to one side",
  "a small drip on the rim"
];

/* Each framing is close, states the distance and keeps the dish high: the
 * hero's title covers the lower third. Checked by tools/framing.js. */
const FRAMINGS = [
  "close-up from 30 cm, the dish high in frame",
  "three-quarter from 40 degrees, very close, the dish high in frame",
  "tight overhead crop, the dish filling the upper two thirds",
  "low eye-level, close to the crumb, the dish high in frame"
];

/* The light: warm and directional in all three, and bright enough to
 * invite. "The background dim" read as a restaurant at night. */
const MOMENTS = [
  "soft warm window light from the left",
  "warm golden backlight, glowing edges",
  "soft warm light from above, inviting"
];

const NEGATIVE = [
  "no whole nuts", "no whole grapes", "no candy", "no text", "no logos",
  "no watermark", "no people", "no hands", "no faces",
  "no polished silverware", "no black background", "no studio lighting",
  "no artificial steam", "no garnish that is not listed",
  /* A family home, not a show kitchen. */
  "no luxury kitchen", "no marble", "no stainless steel", "no perfect symmetry",
  /* Keeps the camera close. */
  "not shot from across a room", "no wide shot", "no empty space around the dish",
  "no blown-out highlights", "no bare wall behind the dish",
  "no cluttered background", "no visible room corners",
  "no wiped plate rim", "no garnish placed for the photo",
  "no even studio-flat lighting",
  "blurry", "grainy", "noisy", "distorted", "deformed", "low quality",
  "oversaturated", "plastic looking", "cgi", "illustration", "cartoon"
].join(", ");

/* Ingredient names for the prompt. Presentation only: allergens always come
 * from the catalogue. */
const PHOTO_NAMES = {
  wheat_flour: "wheat flour", oat_flour: "oat flour", rice_flour: "rice flour",
  chickpea_flour: "chickpea flour", gf_flour_blend: "gluten-free flour blend",
  cornstarch: "cornstarch", rolled_oats: "rolled oats", breadcrumbs: "breadcrumbs",
  gf_breadcrumbs: "gluten-free breadcrumbs", wheat_pasta: "wheat pasta",
  rice_pasta: "rice pasta", rice: "rice", couscous: "couscous", quinoa: "quinoa",
  flour_tortillas: "flour tortillas", corn_tortillas: "corn tortillas",

  egg: "egg", applesauce: "unsweetened applesauce", mashed_banana: "mashed banana",
  ground_flaxseed: "ground flaxseed", chia_seeds: "chia seeds", aquafaba: "aquafaba",

  /* Cheese in a cooked dish is melted: "cheddar cheese" came out as raw
   * shreds laid on top. */
  cow_milk: "milk", butter: "butter", heavy_cream: "heavy cream",
  cheddar: "melted cheddar", parmesan: "grated parmesan",
  mozzarella: "melted mozzarella", plain_yogurt: "plain yogurt",
  greek_yogurt: "greek yogurt", soy_beverage: "soy milk", oat_beverage: "oat milk",
  coconut_milk: "coconut milk", coconut_yogurt: "coconut yogurt", soy_yogurt: "soy yogurt",
  dairy_free_margarine: "dairy-free margarine", nutritional_yeast: "nutritional yeast",

  olive_oil: "olive oil", canola_oil: "canola oil", mashed_avocado: "mashed avocado",
  peanut_butter: "peanut butter", sunflower_seed_butter: "sunflower seed butter",
  soy_butter: "soy butter", tahini: "tahini", almond_butter: "almond butter",
  walnuts: "walnuts",

  chicken: "chicken", ground_turkey: "ground turkey", white_fish: "white fish",
  salmon: "salmon", shrimp: "shrimp", firm_tofu: "firm tofu",
  lentils: "cooked lentils", chickpeas: "chickpeas",

  honey: "honey", maple_syrup: "maple syrup", sugar: "sugar", dates: "pitted dates",

  banana: "banana", apple: "apple", mango: "mango", blueberries: "blueberries",
  raisins: "raisins", dried_apricots: "dried apricots", lemon_juice: "lemon juice",

  sweet_potato: "sweet potato", butternut_squash: "butternut squash",
  carrot: "cooked carrot", raw_carrot: "raw carrot", cucumber: "cucumber",
  zucchini: "zucchini", spinach: "spinach", green_peas: "green peas",
  bell_pepper: "bell pepper", broccoli: "broccoli", onion: "onion", garlic: "garlic",
  crushed_tomatoes: "crushed tomatoes",

  dijon_mustard: "dijon mustard", salt: "salt", cinnamon: "cinnamon",
  vanilla: "vanilla", basil: "basil", ginger: "ginger",
  soy_sauce: "soy sauce", tamari: "tamari", coconut_aminos: "coconut aminos",
  fish_sauce: "fish sauce", baking_powder: "baking powder",
  baking_soda: "baking soda", unsalted_broth: "chicken broth", water: "water"
};

/* The kind of dish, by category. */
const DISH_TYPES = {
  "Breakfast": "breakfast", "Meal": "meal",
  "Snack": "snack", "Dessert": "dessert"
};

/* How the dish is presented, read off its NAME first: "4 portions" says
 * nothing about a quesadilla, and the fallback served quesadillas and a
 * flatbread in a bowl. Each names a count, and a vessel where it matters. */
const SHAPES_BY_NAME = [
  [/\bdip\b.*\bsticks?\b/i,          "one small bowl of dip, vegetable sticks beside it on a plate"],
  [/\bdip\b.*\bpita\b|\bpita\b.*\bdip\b/i, "one small bowl of dip, pita triangles beside it on a plate"],
  [/quesadillas?/i,                   "four golden quesadilla wedges on a plate, the filling showing at the cut"],
  [/pinwheels?/i,                     "four pinwheel slices on a plate, the spiral facing up"],
  [/flatbread/i,                      "four flatbread pieces on a plate, golden at the edges"],
  [/\bpita\b/i,                       "four topped pita rounds on a plate"],
  [/pancakes?|cr[e\u00ea]pes?/i,      "a short stack of three pancakes"],
  [/\bcakes\b/i,                      "three small golden cakes on a plate"],
  [/toast fingers?/i,                 "four toast fingers on a plate, side by side"],
  /* Never "fingers" alone: the model draws a hand. */
  [/\bfingers?\b/i,                   "four small baked bars on a plate, one broken open"],
  [/\bsticks?\b|\bfries\b|\bwedges\b/i, "one small pile of roasted sticks on a plate"],
  [/stuffed (bell )?peppers?/i,       "two stuffed pepper halves on a plate"],
  [/shepherd'?s pie|\bpie\b|lasagn|casserole|gratin/i,
                                      "one square portion on a plate, the layers showing at the cut"],
  [/\bbake\b/i,                       "one generous portion on a plate, the top golden from the oven"],
  /* The servings shapes, read off the name too, whole words only. */
  [/\bbars?\b/i,                       "two cut bars, one stacked on the other"],
  [/\b(bites?|balls?)\b/i,             "four small round bites"],
  [/\bpatties\b/i,                     "two browned patties"],
  [/\brounds\b/i,                      "four topped rounds on a plate"],
  [/\bcups\b/i,                        "one small glass cup, filled"],
  [/smoothie/i,                       "one glass of smooth smoothie, nothing on top"],
  [/pur[e\u00e9]e/i,                   "one small bowl of smooth pur\u00e9e"]
];

/* A soup or a purée that is blended is smooth: "made with butternut squash"
 * drew squash cubes floating on top. */
const BLENDED_DISH = /soup|pur[e\u00e9]e|smoothie/i;
const BLENDS = /\b(blend|blender|pur[e\u00e9]e)/i;
function isBlended(recipe) {
  return BLENDED_DISH.test(recipe.name) && BLENDS.test((recipe.steps || []).join(" "));
}

/* Then the servings field ("12 muffins", "1 loaf"): a small count,
 * photographed close. */
const PRESENTATION = [
  [/muffins?/i,             "three muffins in paper liners, close together"],
  [/cr[e\u00ea]pes?|pancakes?/i, "a short stack of three pancakes"],
  [/patties|galettes?/i,    "two browned patties"],
  [/nuggets?|croquettes?/i, "four baked nuggets"],
  [/meatballs?/i,           "five meatballs"],
  [/bites?|balls?/i,        "four small round bites"],
  [/cookies?|biscuits?/i,   "three cookies overlapping"],
  [/bars?/i,                "two cut bars, one stacked on the other"],
  [/loaf|loaves/i,          "a loaf on a board, two slices cut and leaning"],
  [/frittatas?/i,           "three mini frittatas"],
  [/glass(es)?/i,           "one tall glass, filled"],
  [/\bml\b|cups?/i,        "one shallow bowl, filled to the rim"]
];

function presentationFor(recipe) {
  for (let i = 0; i < SHAPES_BY_NAME.length; i++) {
    if (SHAPES_BY_NAME[i][0].test(recipe.name)) return SHAPES_BY_NAME[i][1];
  }
  if (/soup/i.test(recipe.name)) {
    return isBlended(recipe) ? "one bowl of smooth, velvety soup" : "one bowl of soup, filled to the rim";
  }
  const p = String(recipe.servings || "");
  for (let i = 0; i < PRESENTATION.length; i++) {
    if (PRESENTATION[i][0].test(p)) return PRESENTATION[i][1];
  }
  /* The fallback names a count too, and no table. */
  return "one shallow bowl, filled to the rim";
}

/* What the image must not show for each avoided allergen, by catalogue id:
 * a model breads or glazes by reflex otherwise. */
const EXCLUSIONS = {
  milk: "no cheese, cream or white sauce",
  egg: "no visible egg, no glossy glaze",
  peanut: "no visible peanuts",
  tree_nut: "no visible tree nuts, whole or chopped",
  wheat: "no breadcrumbs, no breaded coating",
  soy: "no visible soy sauce",
  sesame: "no visible sesame seeds",
  fish: "no visible fish",
  shellfish: "no shrimp or crab",
  mustard: "no visible mustard",
  sulphites: "no bright orange dried fruit"
};

function englishName(id, catalogue) {
  if (PHOTO_NAMES[id]) return PHOTO_NAMES[id];
  const d = catalogue[id];
  return d ? d.name.toLowerCase().replace(/\(.*?\)/g, "").trim() : id;
}

/* Deterministic choice: same recipe, same framing, always. */
function seed(text) {
  let h = 0;
  for (const byte of Buffer.from(text, "utf8")) h = (h * 31 + byte) >>> 0;
  return h;
}

function promptFor(recipe, data) {
  const catalogue = data.catalogue;
  const order = ["protein", "flour", "vegetable", "fruit", "dairy", "liquid", "fat", "sweetener"];

  const visible = recipe.ingredients
    .map(function (u) {
      const d = catalogue[u.id];
      if (!d) return null;
      const role = u.role || d.roles[0];
      return { name: englishName(u.id, catalogue), role: role,
               rank: order.indexOf(role) === -1 ? 99 : order.indexOf(role) };
    })
    .filter(Boolean)
    .filter(function (x) { return ["seasoning", "leavening"].indexOf(x.role) === -1; })
    .sort(function (a, b) { return a.rank - b.rank; })
    .map(function (x) { return x.name; });

  /* "Mac and cheese with hidden squash": the hidden one is blended into the
   * sauce. Named among the ingredients, or left in the dish's name, it came
   * out as cubes laid on top, with both trial models. */
  const hiddenMatch = /\s+with hidden ([a-z ]+)$/i.exec(recipe.name);
  const hiddenWord = hiddenMatch ? hiddenMatch[1].trim().toLowerCase() : null;
  const shown = visible
    .filter(function (n) { return !hiddenWord || n.indexOf(hiddenWord) === -1; })
    .slice(0, 6);
  /* Not named at all: "blended invisibly" still drew it. */
  const dishName = hiddenMatch
    ? recipe.name.slice(0, hiddenMatch.index).toLowerCase() + " in a smooth, creamy sauce"
    : recipe.name.toLowerCase();
  /* A smoothie is not cooked: "cooked" drew a layered parfait. */
  const readiness = /smoothie/i.test(recipe.name) ? "freshly blended and ready to drink" : "cooked and ready to eat";

  const present = require(path.join(__dirname, "..", "engine", "engine.js"))
    .analyseAllergens(recipe, catalogue);
  /* Only what the model confuses with this dish: a patty invites
   * breadcrumbs, a fish dish invites shellfish. */
  const REFLEXES = {
    wheat: /pattie|cake|nugget|croquette|ball|bite|fritter/i,
    egg: /pattie|cake|muffin|bread|pancake|fritter/i,
    milk: /puree|soup|sauce|pasta|risotto|oatmeal|mash|rice/i,
    shellfish: /fish|salmon|risotto|rice|paella/i,
    /* A whole word: "pancake" is not a fish cake. */
    fish: /pasta|rice|patty|\bcakes?\b/i
  };
  const exclusions = Object.keys(EXCLUSIONS)
    .filter(function (id) { return present.indexOf(id) === -1; })
    .filter(function (id) { return REFLEXES[id] && REFLEXES[id].test(recipe.name); })
    .map(function (id) { return EXCLUSIONS[id]; })
    /* One only, to stay under 500 characters. The negative prompt still
     * carries every absent allergen. */
    .slice(0, 1);

  const g = seed(recipe.id);
  const presentation = presentationFor(recipe);
  /* Eaten with a spoon or drunk: no crumb to show, nothing to break open. */
  const spooned = /bowl|glass|cup|pile/.test(presentation);
  const framing = spooned
    ? FRAMINGS[g % FRAMINGS.length].replace("close to the crumb", "very close")
    : FRAMINGS[g % FRAMINGS.length];
  /* Same seed as the framing, so one recipe always gets the same kitchen. */
  const surface = SURFACES[g % SURFACES.length];
  const moment = MOMENTS[Math.floor(g / FRAMINGS.length) % MOMENTS.length];
  const dishType = DISH_TYPES[recipe.category] || "home-cooked dish";

  /* One imperfection, on the same seed, so a recipe always gets the same
   * prompt. */
  const marks = spooned
    ? SPOONED_IMPERFECTIONS[g % SPOONED_IMPERFECTIONS.length]
    : IMPERFECTIONS[g % IMPERFECTIONS.length];

  /* The recipe name leads, then how it is presented, then what it is made
   * of: an unnamed dish comes out as a bowl of loose ingredients. A long
   * name pushes past the limit: then three ingredients, then no
   * imperfection, always in that order so the prompt stays the same. */
  function build(count, withMarks) {
    return [
      /* "Cooked and ready to eat" keeps raw ingredients out of the frame. */
      "Homemade " + dishName + ", " + readiness,
      presentation,
      /* A blended dish is drawn smooth only if the list says so. */
      (isBlended(recipe) ? "blended from " : "made with ") + shown.slice(0, count).join(", "),
      framing,
      surface,
      moment,
      /* The imperfection, before the style. */
      withMarks ? marks : null,
      /* Exclusions stated in the prompt itself: FLUX is distilled without
       * negative guidance, so a negative prompt alone is not enough. */
      exclusions.length ? exclusions.join(", ") : null,
      NOTHING_ADDED,
      STYLE
    ].filter(Boolean).join(". ");
  }
  let positive = build(4, true);
  if (positive.length > PROMPT_LIMIT) positive = build(3, true);
  if (positive.length > PROMPT_LIMIT) positive = build(3, false);

  return {
    positive: positive,
    negative: NEGATIVE + ", " + Object.keys(EXCLUSIONS)
      .filter(function (id) { return present.indexOf(id) === -1; })
      .map(function (id) { return EXCLUSIONS[id]; }).join(", "),
    /* For the vision check: does the image look like this dish. */
    dish: recipe.name,
    dishType: dishType,
    /* The review list is for a human reader, not for the model. */
    toVerify: [
      "the dish looks like: " + recipe.name,
      "the visible ingredients match: " + shown.join(", "),
      "no ingredient outside the recipe appears in the image"
    ].concat(exclusions.map(function (x) { return "check: " + x; }))
  };
}

function fingerprint(recipe) {
  return crypto.createHash("sha1")
    .update(recipe.id + "|" + recipe.ingredients.map(function (u) { return u.id; }).sort().join(","))
    .digest("hex").slice(0, 12);
}

function toGenerate(corpus, data, manifest, imagesFolder) {
  manifest = manifest || {};
  const base = imagesFolder || root;

  return corpus.map(function (r) {
    const print = fingerprint(r);
    const current = manifest[r.id];
    /* The manifest says what was verified; the disk says what exists. */
    const onDisk = current && current.file && fs.existsSync(path.join(base, current.file));
    const state = !current ? "missing"
      : (!onDisk ? "file missing"
      : (current.fingerprint !== print ? "stale" : "current"));
    if (state === "current") return null;

    const p = promptFor(r, data);
    return {
      id: r.id, name: r.name, state: state, fingerprint: print,
      file: "images/" + r.id + "-" + print + ".webp",
      prompt: p.positive, negative: p.negative, toVerify: p.toVerify
    };
  }).filter(Boolean);
}

function validateEntry(entry, recipe, imagesFolder) {
  const e = [];
  if (!entry.file) e.push("file missing");
  else if (imagesFolder !== false) {
    const base = imagesFolder || root;
    if (!fs.existsSync(path.join(base, entry.file))) e.push("file not found on disk");
  }
  if (!entry.fingerprint) e.push("fingerprint missing");
  if (recipe && entry.fingerprint !== fingerprint(recipe))
    e.push("stale fingerprint: the ingredients changed after the photo was made");
  if (!entry.reviewedBy) e.push("no review — the image cannot be published");
  if (entry.reviewedBy && /automatic/i.test(entry.reviewedBy)) {
    if (!entry.verification) e.push("automatic review with no vision verdict");
    else if (!entry.verification.recognized) e.push("the vision recognised no ingredient of the recipe");
    else if (entry.verification.engine === "absent") e.push("no vision engine actually checked it");
  }
  if (entry.width && entry.width < MIN_WIDTH)
    e.push("image too small: " + entry.width + " px wide, " + MIN_WIDTH + " required");
  return { ok: e.length === 0, errors: e };
}

/* Who chose a photo. A person on the review page, or, for the photos made
 * before that was required, the automatic check alone. */
const HUMAN_REVIEW = "photo review page";
function isHumanReview(by) { return !!by && !/automatic/i.test(by); }

/* The photos the automatic check put in the app before a person had to
 * choose every photo. The list is closed: an automatic approval outside it
 * publishes nothing. */
const BEFORE_REVIEW_FILE = path.join("generation", "images", "approved-before-review.json");
function approvedBeforeReview(folder) {
  try {
    const list = JSON.parse(fs.readFileSync(path.join(folder || root, BEFORE_REVIEW_FILE), "utf8"));
    return new Set(list.files || []);
  } catch (e) { return new Set(); }
}

/* The allergen families a stale photo may still show: those of the
 * ingredients it was made with that the recipe has since dropped, when the
 * recipe holds no other source of them. Null when the photo does not say
 * which ingredients it was made for. */
function droppedAllergens(entry, recipe, data) {
  if (!Array.isArray(entry.ingredients)) return null;
  const catalogue = (data && data.catalogue) || {};
  const now = new Set(recipe.ingredients.map(function (u) { return u.id; }));
  const held = new Set();
  recipe.ingredients.forEach(function (u) {
    ((catalogue[u.id] || {}).allergens || []).forEach(function (a) { held.add(a); });
  });
  const out = new Set();
  entry.ingredients.filter(function (id) { return !now.has(id); }).forEach(function (id) {
    const def = catalogue[id];
    if (!def) { out.add("an ingredient the catalogue no longer knows (" + id + ")"); return; }
    def.allergens.forEach(function (a) { if (!held.has(a)) out.add(a); });
  });
  return Array.from(out).sort();
}

/* The one rule for a photo reaching the app, applied by publish.js: chosen
 * by a person, checked by the vision, made by a model whose licence allows a
 * paid app, wide enough, and true to the recipe's ingredients. Flags are
 * published but put first on the review page. */
function publishable(entry, recipe, data, options) {
  options = options || {};
  const errors = [], flags = [];
  if (!entry) return { ok: false, errors: ["no photo"], flags: flags };

  if (!entry.file) errors.push("no file");
  else if (options.imagesFolder !== false &&
           !fs.existsSync(path.join(options.imagesFolder || root, entry.file))) {
    errors.push("file not found on disk");
  }

  const human = isHumanReview(entry.reviewedBy);
  if (!entry.reviewedBy) errors.push("never reviewed");
  else if (!human) {
    const before = options.approvedBeforeReview || approvedBeforeReview(options.root);
    if (before.has(entry.file)) {
      flags.push("approved by the automatic check alone, before a person had to choose every photo");
    } else {
      errors.push("approved by the automatic check alone: a person must choose it on the review page");
    }
  }

  const v = entry.verification;
  if (!v || !v.engine || v.engine === "absent") errors.push("no vision check");
  else if (!human) {
    if (!v.recognized) flags.push("the vision recognised no ingredient of the recipe");
    (v.warnings || []).filter(function (w) { return /^to review|look-alike/.test(w); })
      .forEach(function (w) { flags.push(w); });
  }

  if (entry.engine === "simulated") errors.push("a simulated placeholder, not a photo");
  /* The app and the terms say each photo is AI-generated or real: every
   * photo says which. A real photo has no image model to clear. */
  const origin = entry.origin || "ai";
  if (origin !== "ai" && origin !== "real") errors.push("origin must be ai or real, not " + origin);
  if (origin === "real") { /* taken, not drawn */ }
  else if (entry.model) {
    const cleared = ImageModels.check(entry.model.raw || entry.model.name);
    if (!cleared.allowed) errors.push(cleared.reason);
  } else {
    flags.push("the image model was not recorded: its licence cannot be shown");
  }

  if (!entry.width) errors.push("width unknown");
  else if (entry.width < MIN_WIDTH) {
    errors.push("image too small: " + entry.width + " px wide, " + MIN_WIDTH + " required");
  }

  if (!entry.fingerprint) errors.push("fingerprint missing");
  else if (recipe && entry.fingerprint !== fingerprint(recipe)) {
    const dropped = droppedAllergens(entry, recipe, data);
    if (dropped === null) {
      errors.push("made for other ingredients, and which ones was not recorded");
    } else if (dropped.length) {
      errors.push("made for other ingredients: it may show " + dropped.join(", ") +
                  ", which the recipe no longer holds");
    } else {
      flags.push("made for other ingredients, none of them an allergen the recipe dropped: a new photo is due");
    }
  }
  return { ok: errors.length === 0, errors: errors, flags: flags };
}

/* What the app downloads for a master photo: a full-size JPEG and a
 * thumbnail, both named after the master, so they change when it does.
 * Made by tools/app-photos.js at publication. */
function appFilesOf(file) {
  const base = path.basename(file).replace(/\.[a-z]+$/i, "");
  return { image: "images/web/" + base + ".jpg", thumb: "images/thumbs/" + base + ".jpg" };
}

/* The seed of one draw: the same recipe, ingredients, generation and
 * attempt always draw the same image, so a photo can be made again. */
function seedFor(id, print, generation, attempt) {
  return crypto.createHash("sha1")
    .update([id, print, "g" + (generation || 1), "a" + (attempt || 1)].join("|"))
    .digest().readUInt32BE(0) % 2147483647;
}

function visualFor(recipe, result, manifest, imagesFolder) {
  const entry = manifest && manifest[recipe.id];
  const usable = entry && validateEntry(entry, recipe, imagesFolder).ok;
  if (usable && result.status === "as_is") {
    return { type: "photo", file: entry.file };
  }
  return { type: "illustration",
           reason: !usable ? "no reviewed photo"
                               : "the recipe is adapted — the photo would show something else" };
}

if (require.main === module) {
  const data = {
    catalogue: read("data/ingredients.json"),
    substitutions: read("data/substitutions.json"),
    base: read("data/base.json")
  };
  let corpus = read("data/recipes.json");
  for (const p of ["data/imported/imported-recipes.json",
                   "data/generated/generated-recipes.json"]) {
    try { corpus = corpus.concat(read(p)); } catch (e) {}
  }
  let manifest = {};
  try { manifest = read("generation/images/manifest.json"); } catch (e) {}

  const plan = toGenerate(corpus, data, manifest);
  fs.mkdirSync(path.join(root, "generation", "images"), { recursive: true });
  fs.writeFileSync(path.join(root, "generation", "images", "to-generate.json"),
    JSON.stringify(plan, null, 2) + "\n");
  if (!fs.existsSync(path.join(root, "generation", "images", "manifest.json"))) {
    fs.writeFileSync(path.join(root, "generation", "images", "manifest.json"), "{}\n");
  }
  console.log("To generate: " + plan.length + " image(s) of " + corpus.length + " recipes");
  if (plan.length) {
    console.log("\nExample prompt:\n");
    console.log(plan[0].prompt);
    console.log("\nNegative:\n");
    console.log(plan[0].negative);
  }
}

module.exports = { promptFor: promptFor, toGenerate: toGenerate, validateEntry: validateEntry,
                   visualFor: visualFor, fingerprint: fingerprint, STYLE: STYLE, PROMPT_LIMIT: PROMPT_LIMIT,
                   PHOTO_NAMES: PHOTO_NAMES, FRAMINGS: FRAMINGS, MIN_WIDTH: MIN_WIDTH,
                   publishable: publishable, droppedAllergens: droppedAllergens,
                   isHumanReview: isHumanReview, HUMAN_REVIEW: HUMAN_REVIEW,
                   approvedBeforeReview: approvedBeforeReview, BEFORE_REVIEW_FILE: BEFORE_REVIEW_FILE,
                   seedFor: seedFor, appFilesOf: appFilesOf };
