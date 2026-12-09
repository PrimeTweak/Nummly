/* Ratings and the Top rated ranking. A parent's latest rating replaces the
 * earlier one. */
"use strict";
const fs = require("fs");
const path = require("path");

const MIN_VOTES = 5;   /* below this, a recipe does not appear in the ranking */
const WEIGHT = 8;            /* the anchor's weight, counted as imaginary votes */

/* The prior every recipe starts from: fixed, not the observed average of all
 * ratings. */
const ANCHOR = 3.5;

const FILE = path.join(process.env.DATA_DIR || __dirname, "ratings.json");

/* A missing file is no rating yet; a file that cannot be read is an error,
 * never a reason to start over. Recipes and voters live in maps with no
 * prototype, so no id can reach Object.prototype. */
function read() {
  let text;
  try { text = fs.readFileSync(FILE, "utf8"); }
  catch (e) { if (e.code === "ENOENT") return { ratings: Object.create(null) }; throw e; }
  const db = JSON.parse(text);
  if (!db || typeof db !== "object" || !db.ratings || typeof db.ratings !== "object") throw new Error("ratings.json is not a ratings file");
  const ratings = Object.create(null);
  Object.keys(db.ratings).forEach(function (id) {
    ratings[id] = Object.assign(Object.create(null), db.ratings[id]);
  });
  return { ratings: ratings };
}
/* Written to a sibling file and renamed over the original: a crash mid-write
 * leaves the old file whole. */
function write(db) {
  const tmp = FILE + "." + process.pid + ".tmp";
  fs.writeFileSync(tmp, JSON.stringify(db, null, 2));
  fs.renameSync(tmp, FILE);
}
/* Throws when the file exists and cannot be read; the server checks at start. */
function verify() { read(); }

/* A recipe id as the catalogue writes them: lowercase words and dashes. */
function isRecipeId(id) { return typeof id === "string" && /^[a-z0-9]+(-[a-z0-9]+)*$/.test(id) && id.length <= 120; }

/* ratings[recipeId][voter] = { rating, at, band } — voter is a hash of the account,
 * never the address itself. */
/* The age band the ranking groups by: a parent wants what other parents
 * of the same age cooked. */
const AGE_BANDS = [6, 9, 12, 24, 48];
function ageBand(ageMonths) {
  const a = Number(ageMonths);
  if (!Number.isFinite(a)) return null;
  let out = AGE_BANDS[0];
  AGE_BANDS.forEach(function (b) { if (a >= b) out = b; });
  return out;
}

function rate(recipeId, voter, rating, ageMonths) {
  const n = Number(rating);
  if (!Number.isInteger(n) || n < 1 || n > 5) {
    return { ok: false, reason: "the rating must be an integer from 1 to 5" };
  }
  if (!isRecipeId(recipeId) || !voter) return { ok: false, reason: "recipe or account missing" };

  const db = read();
  if (!db.ratings[recipeId]) db.ratings[recipeId] = Object.create(null);
  db.ratings[recipeId][voter] = { rating: n, at: new Date().toISOString(), band: ageBand(ageMonths) };
  write(db);
  return { ok: true, aggregate: aggregate(recipeId, db) };
}

function removeRating(recipeId, voter) {
  if (!isRecipeId(recipeId)) return { ok: false, reason: "recipe or account missing" };
  const db = read();
  if (db.ratings[recipeId]) {
    delete db.ratings[recipeId][voter];
    if (!Object.keys(db.ratings[recipeId]).length) delete db.ratings[recipeId];
    write(db);
  }
  return { ok: true, aggregate: aggregate(recipeId, db) };
}

/* Every rating one person gave, for a deleted account. */
function removeVoter(voter) {
  const db = read();
  Object.keys(db.ratings).forEach(function (recipeId) {
    delete db.ratings[recipeId][voter];
    if (!Object.keys(db.ratings[recipeId]).length) delete db.ratings[recipeId];
  });
  write(db);
}

function ratingBy(recipeId, voter, db) {
  db = db || read();
  const r = db.ratings[recipeId];
  return r && r[voter] ? r[voter].rating : null;
}

function aggregate(recipeId, db) {
  db = db || read();
  const r = db.ratings[recipeId] || {};
  const values = Object.values(r).map((x) => x.rating);
  if (!values.length) return { recipeId: recipeId, votes: 0, average: null, score: null };
  const sum = values.reduce((a, b) => a + b, 0);
  return {
    recipeId: recipeId,
    votes: values.length,
    average: Math.round((sum / values.length) * 10) / 10
  };
}

/* The ranking: identifiers and scores only, within the child's age band
 * when there is one. The caller fetches the recipes. */
function ranking(limit, ageMonths) {
  const band = ageBand(ageMonths);
  if (band !== null) return rankingInBand(limit, band);
  return rankingGlobal(limit);
}

function rankingInBand(limit, band) {
  const db = read();
  const out = [];
  Object.keys(db.ratings).forEach(function (recipeId) {
    const entries = Object.values(db.ratings[recipeId]).filter(function (e) { return e.band === band; });
    if (entries.length < MIN_VOTES) return;
    const sum = entries.reduce(function (a, e) { return a + e.rating; }, 0);
    out.push({ recipeId: recipeId, votes: entries.length, average: Math.round((sum / entries.length) * 10) / 10 });
  });
  out.sort(function (a, b) { return b.average - a.average || b.votes - a.votes; });
  return limit ? out.slice(0, limit) : out;
}

function rankingGlobal(limit) {
  const db = read();
  const out = [];

  Object.keys(db.ratings).forEach(function (recipeId) {
    const a = aggregate(recipeId, db);
    if (a.votes < MIN_VOTES) return;
    const sum = Object.values(db.ratings[recipeId]).reduce((s, x) => s + x.rating, 0);
    /* Bayesian average: (weight * anchor + total) / (weight + votes) */
    const score = (WEIGHT * ANCHOR + sum) / (WEIGHT + a.votes);
    out.push({
      recipeId: recipeId,
      votes: a.votes,
      average: a.average,
      score: Math.round(score * 1000) / 1000
    });
  });

  out.sort(function (a, b) {
    if (b.score !== a.score) return b.score - a.score;
    if (b.votes !== a.votes) return b.votes - a.votes;
    return a.recipeId < b.recipeId ? -1 : 1;
  });
  return limit ? out.slice(0, limit) : out;
}

/* Summaries for several recipes at once, for list display. */
function aggregates(ids, voter) {
  const db = read();
  const out = {};
  (ids || []).forEach(function (id) {
    const a = aggregate(id, db);
    if (voter) a.myRating = ratingBy(id, voter, db);
    out[id] = a;
  });
  return out;
}

/* How many recipes are near the threshold: whether the ranking is about
 * to fill or stay empty. */
function progress() {
  const db = read();
  const account = { none: 0, onTheWay: 0, ranked: 0 };
  Object.keys(db.ratings).forEach(function (id) {
    const n = Object.keys(db.ratings[id]).length;
    if (n >= MIN_VOTES) account.ranked++;
    else if (n > 0) account.onTheWay++;
  });
  return account;
}

module.exports = {
  ageBand: ageBand,
  TOP: 15,
  MIN_VOTES: MIN_VOTES, WEIGHT: WEIGHT, ANCHOR: ANCHOR,
  rate: rate, removeRating: removeRating, removeVoter: removeVoter, ratingBy: ratingBy,
  verify: verify, isRecipeId: isRecipeId,
  aggregate: aggregate, aggregates: aggregates, ranking: ranking,
  progress: progress
};
