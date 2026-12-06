#!/usr/bin/env node
/* Two pieces of code that must use the same word: checks that a rename did
 * not reach only one side. */
"use strict";
const fs = require("fs");
const path = require("path");
const root = path.join(__dirname, "..");
const read = (p) => fs.readFileSync(path.join(root, p), "utf8");
const readJSON = (p) => JSON.parse(read(p));

const problems = [];
const checked = [];

function agree(label, produced, accepted, where) {
  checked.push(label);
  produced.forEach(function (v) {
    if (accepted.indexOf(v) === -1) {
      problems.push(label + ': "' + v + '" is produced but ' + where +
        " does not accept it  (accepted: " + accepted.join(", ") + ")");
    }
  });
}

/* ---------- 1. image states: images.js produces, cycle.js compares ---------- */
const imagesSrc = read("generation/images.js");
const cycleSrc = read("tools/cycle.js");
const statesProduced = (imagesSrc.match(/state = [^;]+;/s) || [""])[0]
  .match(/"([^"]+)"/g) || [];
const statesCompared = (cycleSrc.match(/p\.state === "([^"]+)"/g) || [])
  .map(function (m) { return m.match(/"([^"]+)"/)[1]; });
statesCompared.forEach(function (v) {
  const clean = statesProduced.map(function (s) { return s.replace(/"/g, ""); });
  if (clean.indexOf(v) === -1) {
    problems.push('image state: cycle.js compares against "' + v +
      '" which images.js never produces  (it produces: ' + clean.join(", ") + ")");
  }
});
checked.push("image states");

/* ---------- 2. the vision must name food in the catalogue's language ------- */
const visionSrc = read("generation/vision.js");
const catalogue = readJSON("data/ingredients.json");
const firstName = catalogue[Object.keys(catalogue)[0]].name;
const catalogueIsEnglish = !/[éèêàçùâîôœ]/.test(
  Object.keys(catalogue).map(function (k) { return catalogue[k].name; }).join(" "));
/* Read the language out of the foods field of the prompt, which is the line
 * that actually tells the model what to answer. */
const foodLine = (visionSrc.match(/"foods":\s*\[[^\]]*\]/) || [""])[0];
const visionAsksEnglish = /in English/i.test(foodLine);
const visionAsksFrench = /en fran[cç]ais/i.test(foodLine);
if (!visionAsksEnglish && !visionAsksFrench) {
  problems.push("vision language: the prompt does not state which language the " +
    "food names should come back in — the comparison against the catalogue " +
    "then depends on luck");
}
checked.push("vision language");
if (catalogueIsEnglish !== visionAsksEnglish) {
  problems.push("vision language: the catalogue names food in " +
    (catalogueIsEnglish ? "English" : "French") + ' (e.g. "' + firstName +
    '") but the vision prompt asks for ' + (visionAsksEnglish ? "English" : "French") +
    " — nothing will ever match and every photo gets rejected");
}

/* ---------- 3. roles: the catalogue produces, substitutions consume -------- */
const rolesInCatalogue = new Set();
Object.keys(catalogue).forEach(function (k) {
  (catalogue[k].roles || []).forEach(function (r) { rolesInCatalogue.add(r); });
});
const rolesInSubs = new Set();
readJSON("data/substitutions.json").forEach(function (s) {
  if (s.role) rolesInSubs.add(s.role);
});
agree("roles", Array.from(rolesInSubs), Array.from(rolesInCatalogue), "the catalogue");

/* ---------- 4. allergens: base.json declares, the catalogue references ----- */
const allergensDeclared = readJSON("data/base.json").allergens.map(function (a) { return a.id; });
const allergensUsed = new Set();
Object.keys(catalogue).forEach(function (k) {
  (catalogue[k].allergens || []).forEach(function (a) { allergensUsed.add(a); });
});
agree("allergens", Array.from(allergensUsed), allergensDeclared, "base.json");

/* ---------- 5. the vision vocabulary must cover every allergen family ------ */
const vocabFamilies = (visionSrc.match(/^\s{2}(\w+):\s*\[/gm) || [])
  .map(function (m) { return m.trim().replace(":", "").replace("[", "").trim(); });
allergensDeclared.forEach(function (a) {
  if (vocabFamilies.indexOf(a) === -1) {
    problems.push('vision vocabulary: allergen family "' + a +
      '" is declared in base.json but has no entry in vision.js — an intruder ' +
      "from that family would never be caught");
  }
});
checked.push("vision vocabulary");

/* ---------- 6. age rules must target ingredients that exist ---------------- */
readJSON("data/base.json").ageRules.forEach(function (r) {
  if (!catalogue[r.target]) {
    problems.push('age rule: targets "' + r.target + '" which is not in the catalogue');
  }
  if (r.action && r.action.to && !catalogue[r.action.to]) {
    problems.push('age rule: swaps to "' + r.action.to + '" which is not in the catalogue');
  }
});
checked.push("age rules");

/* ---------- 7. image aspect ratio: FLUX is trained square ------------------ */
const engineSrc = read("generation/image-engines.js");
const w = (engineSrc.match(/DRAWTHINGS_WIDTH \|\| (\d+)/) || [])[1];
const h = (engineSrc.match(/DRAWTHINGS_HEIGHT \|\| (\d+)/) || [])[1];
checked.push("image aspect");
if (w && h && w !== h) {
  problems.push("image aspect: the default is " + w + "x" + h + ", which is not square. " +
    "FLUX schnell is trained at 1:1 and a forced 3:2 frame comes back as an " +
    "embossed relief through the API. Measured, at length. Keep width and " +
    "height equal.");
}
/* And wide enough that a card crop is not upscaled on an iPhone Pro Max. */
if (w && Number(w) < 1320) {
  problems.push("image aspect: " + w + " px is below the 1320 px an iPhone Pro Max " +
    "needs, so every card would be upscaled on screen");
}

/* ---------- 8. purchases: the app sells, the server accepts --------------- */
const Apple = require(path.join(root, "server/apple.js"));
const sold = ((read("ios/App/App/Services/Subscription.swift")
  .match(/static let productIDs\s*=\s*\[([^\]]*)\]/) || [])[1] || "").match(/"([^"]+)"/g) || [];
if (!sold.length) problems.push("purchases: no product identifiers found in Subscription.swift");
agree("purchases", sold.map(function (s) { return s.replace(/"/g, ""); }), Apple.PRODUCT_IDS,
  "server/apple.js");
const bundleId = (read("ios/project.yml").match(/PRODUCT_BUNDLE_IDENTIFIER:\s*(\S+)/) || [])[1];
if (bundleId !== Apple.BUNDLE_ID) {
  problems.push('purchases: the app is built as "' + bundleId + '" while server/apple.js accepts ' +
    'receipts for "' + Apple.BUNDLE_ID + '" only');
}

/* ---------- report -------------------------------------------------------- */

/* The label lexicon must cover all eleven allergen families: the recipe
 * catalogue alone cannot read industrial label terms. */
(function lexiconCoverage() {
  var lexPath = path.join(__dirname, "..", "data", "label-lexicon.json");
  if (!fs.existsSync(lexPath)) {
    problems.push("data/label-lexicon.json is missing — the scanner falls back " +
                  "to the recipe catalogue and cannot read a product label");
    return;
  }
  var lex = JSON.parse(fs.readFileSync(lexPath, "utf8"));
  var base = JSON.parse(fs.readFileSync(
    path.join(__dirname, "..", "data", "base.json"), "utf8"));
  var covered = {};
  Object.keys(lex.allergens || {}).forEach(function (t) {
    covered[lex.allergens[t]] = (covered[lex.allergens[t]] || 0) + 1;
  });
  (base.allergens || []).forEach(function (a) {
    if (!covered[a.id]) {
      problems.push("allergen '" + a.id + "' has no term in the label lexicon — " +
                    "the scanner cannot detect it on a package");
    }
  });
})();

checked.push("label lexicon");

/* Every allergen family needs a glyph in AllergenGlyphs.swift. */
(function allergenGlyphs() {
  const swift = path.join(__dirname, "..", "ios", "App", "App",
                          "Illustration", "AllergenGlyphs.swift");
  if (!fs.existsSync(swift)) return;
  const code = fs.readFileSync(swift, "utf8");
  const cases = (code.match(/case "[a-z_]+"/g) || [])
    .map(function (c) { return c.slice(6, -1); });

  const base = JSON.parse(fs.readFileSync(
    path.join(__dirname, "..", "data", "base.json"), "utf8"));

  (base.allergens || []).forEach(function (a) {
    if (cases.indexOf(a.id) === -1) {
      problems.push("allergen '" + a.id + "' has no glyph in AllergenGlyphs.swift " +
        "— it falls through to a plain circle, silently");
    }
  });
})();

checked.push("allergen glyphs");

/* ---------- 9. the app's calls: every route exists, every field is read ---- */
/* Each function of the app's server client names a path, a method and the
 * fields it sends; the server must have that route and read those fields. A
 * rating once went out as "note" to a route that reads "rating". */
(function serverCalls() {
  const client = read("ios/App/App/Core/Repository.swift");
  const server = read("server/server.js");
  const routeKeys = Object.keys(require(path.join(root, "server/server.js")).routes);
  client.split(/\n    func /).slice(1).forEach(function (fn) {
    const name = fn.slice(0, fn.indexOf("("));
    const target = fn.match(/request\("(api\/[^"]+)"/);
    if (!target) return;
    const method = (fn.match(/httpMethod = "(\w+)"/) || [null, "GET"])[1];
    const route = method + " /" + target[1];
    if (routeKeys.indexOf(route) === -1) {
      problems.push("server calls: " + name + "() calls " + route + ", which the server does not have");
      return;
    }
    const at = server.indexOf('"' + route + '"');
    const handler = server.slice(at, server.indexOf("\n  },", at));
    const accepted = (handler.match(/body\.(\w+)/g) || []).map(function (m) { return m.slice(5); });
    const sent = (fn.match(/(?:\["|[\[,]\s*)"(\w+)":/g) || []).concat(fn.match(/body\["(\w+)"\]/g) || [])
      .map(function (m) { return m.match(/"(\w+)"/)[1]; });
    sent.forEach(function (field) {
      if (accepted.indexOf(field) === -1) {
        problems.push("server calls: " + name + '() sends "' + field + '" to ' + route +
          ", which reads only " + (accepted.join(", ") || "no field"));
      }
    });
  });
})();
checked.push("server calls");

/* ---------- 10. age stages: the app names the band the server ranks by ----- */
(function ageBands() {
  const stages = (read("ios/App/App/Screens/Onboarding.swift").match(/\.init\(min: (\d+), start:/g) || [])
    .map(function (m) { return Number(m.match(/\d+/)[0]); });
  const bands = (read("server/ratings.js").match(/AGE_BANDS = \[([^\]]*)\]/) || [null, ""])[1]
    .split(",").map(function (x) { return Number(x.trim()); }).filter(Boolean);
  if (!stages.length || stages.join(",") !== bands.join(",")) {
    problems.push("age bands: the app's stages begin at " + stages.join(", ") + " months, the server ranks by " +
      bands.join(", ") + " — the offer would name a band the ranking does not use");
  }
})();
checked.push("age bands");

if (!problems.length) {
  console.log("Agreement check passed — " + checked.length + " vocabularies line up: " +
    checked.join(", ") + ".");
  process.exit(0);
}
console.error("\nCROSS-MODULE DISAGREEMENT (" + problems.length + ")");
problems.forEach(function (p) { console.error("  x " + p); });
console.error("\nBoth sides are valid on their own. The failure only shows at runtime.\n");
process.exit(1);
