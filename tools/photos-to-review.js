"use strict";
/* Lists the published photos the vision flagged for a human look, with
 * the reason. A bad one is marked Redo on the review page
 * (PHOTOS-REVIEW.command), and PHOTOS-REDO.command remakes it. */

const fs = require("fs");
const path = require("path");

const root = path.join(__dirname, "..");
const manifest = JSON.parse(fs.readFileSync(path.join(root, "generation/images/manifest.json"), "utf8"));

const toReview = [];
Object.keys(manifest).forEach(function (id) {
  const v = manifest[id] && manifest[id].verification;
  const reasons = ((v && v.warnings) || []).filter(function (m) { return /^to review|look-alike/.test(m); });
  if (reasons.length) toReview.push({ id: id, file: manifest[id].file, reasons: reasons });
});

if (!toReview.length) { console.log("Nothing to review: every published photo passed clean."); }
else {
  console.log(toReview.length + " photo(s) to look at. A wrong one: Redo on the review page (PHOTOS-REVIEW.command).");
  console.log("");
  toReview.forEach(function (p) {
    console.log("  " + p.id);
    p.reasons.forEach(function (m) { console.log("      " + m.replace(/^to review — /, "")); });
    console.log("      " + p.file);
  });
}
