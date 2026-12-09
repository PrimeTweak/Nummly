/* What the app downloads, made from each master PNG by publish.js: a JPEG of
 * the same size, about a seventh of the weight and the same to the eye, and
 * a 240 px JPEG thumbnail for the lists. The PNG stays the master, in
 * images/, and is never sent to a phone. Made with sips, the image tool
 * every Mac has; the GitHub workflows run on macOS too. */
"use strict";
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");
const Images = require("../generation/images.js");

/* JPEG quality: 82 is the same to the eye as the PNG at full size,
 * measured on a crop; a thumbnail is seen small. */
const QUALITY = { image: 82, thumb: 80 };
const THUMB_SIZE = 240;

function isJPEG(file) {
  try {
    const fd = fs.openSync(file, "r");
    const b = Buffer.alloc(3);
    fs.readSync(fd, b, 0, 3, 0);
    fs.closeSync(fd);
    return b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff;
  } catch (e) { return false; }
}

/* Made once: the master's name carries its ingredients and generation, so
 * what is made from it never has to change. */
function fresh(dst, src) {
  return fs.existsSync(dst) && isJPEG(dst) && fs.statSync(dst).mtimeMs >= fs.statSync(src).mtimeMs;
}

function make(root, file) {
  const out = Images.appFilesOf(file);
  const src = path.join(root, file);
  if (!fs.existsSync(src)) return Object.assign(out, { error: "master photo missing: " + file });
  const jobs = [
    [out.image, ["-s", "format", "jpeg", "-s", "formatOptions", String(QUALITY.image)]],
    [out.thumb, ["-Z", String(THUMB_SIZE), "-s", "format", "jpeg", "-s", "formatOptions", String(QUALITY.thumb)]]
  ];
  let made = 0;
  for (const [rel, options] of jobs) {
    const dst = path.join(root, rel);
    if (fresh(dst, src)) continue;
    try {
      fs.mkdirSync(path.dirname(dst), { recursive: true });
      execFileSync("sips", options.concat([src, "--out", dst]), { stdio: "ignore" });
    } catch (e) {
      return Object.assign(out, { error: "the app's JPEG could not be made (" + (e.code || e.message) + ")" });
    }
    if (!isJPEG(dst)) return Object.assign(out, { error: "the app's JPEG came out unreadable: " + rel });
    made++;
  }
  return Object.assign(out, { made: made });
}

/* Files in images/web and images/thumbs that no published photo uses any
 * more: the copies of a replaced photo, or the PNG thumbnails of before. */
function leftovers(root, kept) {
  const keep = new Set(kept);
  const out = [];
  ["images/web", "images/thumbs"].forEach(function (dir) {
    let names = [];
    try { names = fs.readdirSync(path.join(root, dir)); } catch (e) { return; }
    names.filter(function (f) { return /\.(png|jpe?g|webp)$/i.test(f); })
      .map(function (f) { return dir + "/" + f; })
      .filter(function (f) { return !keep.has(f); })
      .forEach(function (f) { out.push(f); });
  });
  return out;
}

module.exports = { make: make, leftovers: leftovers, isJPEG: isJPEG, QUALITY: QUALITY, THUMB_SIZE: THUMB_SIZE };
