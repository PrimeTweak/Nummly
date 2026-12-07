/* Sign in with Apple. The identity token is checked against Apple's
 * published keys before an account opens; the account holds Apple's opaque
 * user id only, never a name or an address. */
"use strict";
const crypto = require("crypto");

const ISSUER = "https://appleid.apple.com";
const KEYS_TTL_MS = 24 * 3600 * 1000;
/* A token naming an unknown key forces one fresh download a minute at most:
 * Apple rotates its keys, a stranger can invent key ids. */
const REFETCH_MS = 60 * 1000;

function refuse(reason) { return { ok: false, reason: reason }; }
function readJson(part) {
  try { return JSON.parse(Buffer.from(String(part), "base64url").toString("utf8")); }
  catch (e) { return null; }
}
function sha256(text) { return crypto.createHash("sha256").update(String(text)).digest("hex"); }

/* Apple's signing keys, kept a day. `download` returns the JWKS object. */
function keyStore(download) {
  let keys = [];
  let fetchedAt = 0;
  return async function keyFor(kid) {
    const known = keys.find(function (k) { return k.kid === kid; });
    const stale = Date.now() - fetchedAt > KEYS_TTL_MS;
    if ((stale || !known) && Date.now() - fetchedAt > (stale ? 0 : REFETCH_MS)) {
      const set = await download();
      keys = (set && Array.isArray(set.keys)) ? set.keys : [];
      fetchedAt = Date.now();
    }
    return keys.find(function (k) { return k.kid === kid; }) || null;
  };
}

async function downloadKeys() {
  const r = await fetch(ISSUER + "/auth/keys");
  if (!r.ok) throw new Error("Apple keys answered " + r.status);
  return r.json();
}

/* Signed by one of Apple's keys, issued by Apple, for this app, unexpired. */
async function verifySigned(token, options) {
  const parts = String(token || "").split(".");
  if (parts.length !== 3) return refuse("not a signed token");
  const header = readJson(parts[0]);
  const payload = readJson(parts[1]);
  if (!header || !payload) return refuse("unreadable token");
  if (header.alg !== "RS256") return refuse("unexpected algorithm");

  const jwk = await options.keyFor(header.kid);
  if (!jwk) return refuse("unknown signing key");
  let key;
  try { key = crypto.createPublicKey({ key: jwk, format: "jwk" }); }
  catch (e) { return refuse("unusable signing key"); }
  const signed = crypto.verify("RSA-SHA256", Buffer.from(parts[0] + "." + parts[1]), key,
                               Buffer.from(parts[2], "base64url"));
  if (!signed) return refuse("bad signature");

  if (payload.iss !== ISSUER) return refuse("unexpected issuer");
  const audiences = Array.isArray(payload.aud) ? payload.aud : [payload.aud];
  if (audiences.indexOf(options.audience) === -1) return refuse("unexpected audience");
  if (!(Number(payload.exp) * 1000 > Date.now())) return refuse("expired");
  return { ok: true, payload: payload };
}

/* The token must also carry the hash of the nonce the app drew for this
 * sign-in: a token seen once cannot be replayed by someone else. */
async function verifyIdentityToken(token, nonce, options) {
  const v = await verifySigned(token, options);
  if (!v.ok) return v;
  if (!nonce || v.payload.nonce !== sha256(nonce)) return refuse("nonce mismatch");
  if (typeof v.payload.sub !== "string" || !v.payload.sub) return refuse("no subject");
  return { ok: true, subject: v.payload.sub };
}

/* A server-to-server notice: a user stopped using Sign in with Apple with
 * this app, deleted their Apple Account, or changed their e-mail relay.
 * `events` arrives as a JSON string; an object is read too. */
async function verifyNotification(token, options) {
  const v = await verifySigned(token, options);
  if (!v.ok) return v;
  let event = v.payload.events;
  if (typeof event === "string") {
    try { event = JSON.parse(event); } catch (e) { return refuse("unreadable event"); }
  }
  if (Array.isArray(event)) event = event[0];
  if (!event || typeof event.type !== "string") return refuse("no event");
  if (typeof event.sub !== "string" || !event.sub) return refuse("no subject");
  return { ok: true, type: event.type, subject: event.sub };
}

/* Token revocation needs a Sign in with Apple key: APPLE_TEAM_ID,
 * APPLE_SIGNIN_KEY_ID and APPLE_SIGNIN_KEY (the .p8 contents). Without them,
 * an account is still deleted; Apple keeps the app in the user's list. */
function revocationSettings(env, clientId) {
  if (!env.APPLE_TEAM_ID || !env.APPLE_SIGNIN_KEY_ID || !env.APPLE_SIGNIN_KEY) return null;
  return { teamId: env.APPLE_TEAM_ID, keyId: env.APPLE_SIGNIN_KEY_ID, clientId: clientId,
           privateKey: String(env.APPLE_SIGNIN_KEY).replace(/\\n/g, "\n") };
}

/* The client secret Apple asks for: a five-minute token signed with that key. */
function clientSecret(s) {
  const now = Math.floor(Date.now() / 1000);
  const part = function (o) { return Buffer.from(JSON.stringify(o)).toString("base64url"); };
  const head = part({ alg: "ES256", kid: s.keyId });
  const body = part({ iss: s.teamId, iat: now, exp: now + 300, aud: ISSUER, sub: s.clientId });
  const signature = crypto.sign("SHA256", Buffer.from(head + "." + body),
                                { key: s.privateKey, dsaEncoding: "ieee-p1363" });
  return head + "." + body + "." + signature.toString("base64url");
}

function form(s, fields) {
  return new URLSearchParams(Object.assign({ client_id: s.clientId, client_secret: clientSecret(s) }, fields));
}

/* The one-time code from the sign-in, traded for the refresh token that
 * revocation needs later. Null when Apple refuses. */
async function refreshTokenFor(code, s, post) {
  const r = await post(ISSUER + "/auth/token", form(s, { code: code, grant_type: "authorization_code" }));
  if (!r.ok) return null;
  const d = await r.json();
  return d && d.refresh_token ? d.refresh_token : null;
}

async function revoke(refreshToken, s, post) {
  const r = await post(ISSUER + "/auth/revoke",
                       form(s, { token: refreshToken, token_type_hint: "refresh_token" }));
  return r.ok;
}

function postForm(url, body) {
  return fetch(url, { method: "POST", body: body,
                      headers: { "Content-Type": "application/x-www-form-urlencoded" } });
}

module.exports = {
  ISSUER: ISSUER, keyStore: keyStore, downloadKeys: downloadKeys,
  verifyIdentityToken: verifyIdentityToken, verifyNotification: verifyNotification,
  revocationSettings: revocationSettings,
  refreshTokenFor: refreshTokenFor, revoke: revoke, postForm: postForm
};
