#!/usr/bin/env node
/* Checks Draw Things before a photo run: is it listening, is the selected
 * model one whose licence allows a paid app, and how many images the run
 * would make. */
"use strict";

const BASE = process.env.DRAWTHINGS_URL || "http://127.0.0.1:7860";

/* Asks for the model's name when Draw Things does not give it. Enter keeps
 * the one typed last time. No window to ask in: nothing is assumed. */
function typed(previous) {
  if (!process.stdin.isTTY) return Promise.resolve("");
  const rl = require("readline").createInterface({ input: process.stdin, output: process.stdout });
  console.log("");
  console.log("  Draw Things does not say which model is selected.");
  console.log("  Look at the Model menu at the top left of Draw Things,");
  return new Promise(function (resolve) {
    rl.question("  and type its name here" + (previous ? " (Enter keeps " + previous + ")" : "") + ": ",
      function (answer) { rl.close(); resolve(answer.trim() || previous || ""); });
  });
}

async function ask(route) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 4000);
  try {
    const r = await fetch(BASE + route, { signal: controller.signal });
    clearTimeout(timer);
    if (!r.ok) return null;
    return await r.json();
  } catch (e) {
    clearTimeout(timer);
    return null;
  }
}

(async function () {
  const problems = [];
  const notes = [];

  /* 1. Is anything listening? */
  const status = await ask("/");
  if (!status) {
    console.error("");
    console.error("  DRAW THINGS DOES NOT ANSWER");
    console.error("");
    console.error("  " + BASE + " is silent.");
    console.error("");
    console.error("  In Draw Things:");
    console.error("    1. the GEAR icon, in the LEFT bar");
    console.error("    2. the  Advanced  tab");
    console.error("    3. scroll down to  API Server");
    console.error("");
    console.error("  Four settings, and the second is the one that gets missed:");
    console.error("    Server Online   On  (the dot must be green)");
    console.error("    Protocol        HTTP     <-- NOT gRPC");
    console.error("    Port            the one the app offers");
    console.error("                    (often 7860, sometimes 7859)");
    console.error("    TLS             Off");
    console.error("");
    console.error("  Leave Draw Things open, then run again.");
    console.error("");
    process.exit(1);
  }

  /* 2. Which model is selected, and does its licence allow a paid app? */
  const ImageModels = require("../generation/image-models.js");
  const History = require("../generation/photo-history.js");
  let raw = require("../generation/image-engines.js").modelOf(status);
  let source = "read";
  if (!raw) {
    /* This version of Draw Things does not say: the person running the
     * photos types it, and it is checked the same way. */
    const previous = History.currentModel();
    raw = await typed(previous && previous.source === "declared" ? previous.raw : "");
    source = "declared";
  }
  const cleared = ImageModels.check(raw);
  if (!cleared.allowed) {
    problems.push(cleared.reason + ".\n" +
      "      Only these models make photos for the app (their licence allows it):\n" +
      ImageModels.names().map(function (n) { return "        " + n; }).join("\n") + "\n" +
      "      In Draw Things, pick one in the Model menu at the top left.");
  } else {
    History.setModel({ id: cleared.id, name: cleared.name, licence: cleared.licence,
                       raw: raw, source: source });
    notes.push("model: " + cleared.name + " (" + cleared.licence + ")" +
               (source === "declared" ? ", as typed" : ""));
    if (cleared.conditions) notes.push("licence conditions: " + cleared.conditions);
  }

  /* 3. How many images would run, and what does that cost? */
  const path = require("path");
  const fs = require("fs");
  const root = path.join(__dirname, "..");
  /* The whole corpus, as the cycle counts it, generated recipes included. */
  const recipes = ["data/recipes.json", "data/imported/imported-recipes.json",
                   "data/generated/generated-recipes.json"].reduce(function (out, f) {
    try {
      const d = JSON.parse(fs.readFileSync(path.join(root, f), "utf8"));
      return out.concat(Array.isArray(d) ? d : (d.recipes || d.imported || d.generated || []));
    } catch (e) { return out; }
  }, []);
  let manifest = {};
  try {
    manifest = JSON.parse(fs.readFileSync(
      path.join(root, "generation/images/manifest.json"), "utf8"));
  } catch (e) { /* first run */ }

  const toMake = recipes.filter(function (r) { return !manifest[r.id]; });
  notes.push(toMake.length + " image(s) to make, of " + recipes.length + " recipes");

  console.log("");
  console.log("  BEFORE STARTING");
  console.log("  " + "-".repeat(46));
  notes.forEach(function (n) { console.log("  ok   " + n); });

  if (problems.length) {
    console.log("");
    problems.forEach(function (p) { console.log("  ⚠    " + p); });
    console.log("");
    console.log("  Fix it in Draw Things, then run again.");
    console.log("");
    process.exit(1);
  }

  console.log("");
  console.log("  Everything is ready.");
  console.log("");
})();
