/* The image models whose licence allows photos in a paid app. A model not
 * named here makes no photo: a "[dev]" model, FLUX.1 Krea [dev] and
 * FLUX.2 [klein] 9B forbid commercial use, and an unknown fine-tune has an
 * unknown licence. Licences read on the model pages, 9 December 2026. */
"use strict";

const ALLOWED = [
  { id: "flux-1-schnell", name: "FLUX.1 [schnell]", licence: "Apache-2.0",
    page: "https://huggingface.co/black-forest-labs/FLUX.1-schnell",
    match: /\bflux 1\b.*\bschnell\b/ },
  { id: "flux-2-klein-4b", name: "FLUX.2 [klein] 4B", licence: "Apache-2.0",
    page: "https://huggingface.co/black-forest-labs/FLUX.2-klein-4B",
    match: /\bflux 2\b.*\bklein\b.*\b4b\b/ },
  { id: "z-image-turbo", name: "Z-Image Turbo", licence: "Apache-2.0",
    page: "https://huggingface.co/Tongyi-MAI/Z-Image-Turbo",
    match: /\bz image\b.*\bturbo\b/ },
  { id: "qwen-image", name: "Qwen-Image", licence: "Apache-2.0",
    page: "https://huggingface.co/Qwen/Qwen-Image-2512",
    match: /\bqwen image\b/ },
  { id: "gpt-image-1", name: "OpenAI gpt-image-1", licence: "OpenAI terms of use",
    page: "https://openai.com/policies/terms-of-use",
    match: /^gpt image 1$/ }
];

/* Words that rule a model out even when an allowed name is in it. */
const REFUSED = /\b(dev|krea|9b)\b/;

function normalize(raw) {
  return String(raw || "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
}

/* What a model name, as Draw Things or the API reports it, is allowed to do. */
function check(raw) {
  const name = normalize(raw);
  if (!name) return { allowed: false, raw: raw || "", reason: "the image model is not known" };
  if (name === "simulated") {
    return process.env.ACCEPT_SIMULATED
      ? { allowed: true, id: "simulated", name: "simulated placeholder", licence: "none", raw: raw }
      : { allowed: false, raw: raw, reason: "the simulated engine makes placeholders, not photos" };
  }
  const refused = name.match(REFUSED);
  const model = refused ? null : ALLOWED.find(function (m) { return m.match.test(name); });
  if (!model) {
    return { allowed: false, raw: raw,
             reason: "\"" + raw + "\" is not on the list of models whose licence allows a paid app" +
                     (refused ? " (\"" + refused[1] + "\" models forbid commercial use)" : "") };
  }
  return { allowed: true, id: model.id, name: model.name, licence: model.licence, raw: raw };
}

/* The same check, as an error that stops a photo run. */
function require_(raw) {
  const c = check(raw);
  if (!c.allowed) throw new Error("image model refused — " + c.reason);
  return c;
}

/* For people: the models a run accepts. */
function names() {
  return ALLOWED.filter(function (m) { return m.id !== "gpt-image-1"; })
    .map(function (m) { return m.name; });
}

module.exports = { ALLOWED: ALLOWED, check: check, require: require_, names: names, normalize: normalize };
