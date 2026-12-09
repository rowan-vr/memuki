// Passkey ceremonies for the account page, and for apps that use passkeys in
// the browser: sign in, create an account, add a passkey, and confirm it's you. The buttons stay
// hidden in browsers without WebAuthn.
"use strict";

const fromB64 = (s) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
const toB64 = (b) => btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=/g, "");

async function post(path, body) {
  const res = await fetch(path, {
    method: "POST",
    headers: body ? { "Content-Type": "application/json" } : {},
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!res.ok) {
    const error = await res.json().catch(() => ({}));
    throw new Error(error.error || "Something went wrong. Please try again.");
  }
  return res.status === 204 ? null : res.json();
}

async function register(base) {
  const { publicKey } = await post(`${base}/begin`);
  publicKey.challenge = fromB64(publicKey.challenge);
  publicKey.user.id = fromB64(publicKey.user.id);
  for (const c of publicKey.excludeCredentials || []) c.id = fromB64(c.id);
  // Some passkey providers (1Password) only make PRF secrets for passkeys
  // that asked for them when created, so every new passkey asks; when the
  // app wants the secret, ask for it now too (not every provider gives it
  // on creation).
  publicKey.extensions = { ...publicKey.extensions, prf: prfKey ? await prfEval() : {} };
  const cred = await navigator.credentials.create({ publicKey });
  // The server didn't ask for prf (the page did), so it would refuse it.
  const { prf, ...extensions } = cred.getClientExtensionResults();
  return withPrf(cred, prf, await post(`${base}/finish`, {
    id: cred.id, rawId: toB64(cred.rawId), type: cred.type,
    authenticatorAttachment: cred.authenticatorAttachment,
    clientExtensionResults: extensions,
    response: {
      clientDataJSON: toB64(cred.response.clientDataJSON),
      attestationObject: toB64(cred.response.attestationObject),
      transports: cred.response.getTransports ? cred.response.getTransports() : [],
    },
  }));
}

// The app's X25519 public key, when it wants the passkey's PRF output to
// unlock or add a key slot. The output goes back to the app sealed to that
// key, never to the server, and never readable in the browser's history.
const prfKey = new URLSearchParams(location.search).get("prf_key");
const text = (s) => new TextEncoder().encode(s);

// A fresh copy of a binary value as Uint8Array. Passkey providers in
// extensions (1Password) may hand over typed arrays from another realm,
// plain arrays, or base64url strings where WebAuthn says ArrayBuffer.
function bytes(v) {
  if (typeof v === "string") return fromB64(v);
  if (Object.prototype.toString.call(v) === "[object ArrayBuffer]") return new Uint8Array(v.slice(0));
  if (v && v.buffer && typeof v.byteLength === "number") {
    return new Uint8Array(v.buffer.slice(v.byteOffset || 0, (v.byteOffset || 0) + v.byteLength));
  }
  return Uint8Array.from(v);
}

async function handOffPrf(next, rawId, output) {
  try {
    rawId = bytes(rawId);
    output = bytes(output);
    const app = await crypto.subtle.importKey("raw", fromB64(prfKey), { name: "X25519" }, false, []);
    const eph = await crypto.subtle.generateKey({ name: "X25519" }, true, ["deriveBits"]);
    const shared = await crypto.subtle.deriveBits({ name: "X25519", public: app }, eph.privateKey, 256);
    const hkdf = await crypto.subtle.importKey("raw", shared, "HKDF", false, ["deriveKey"]);
    const key = await crypto.subtle.deriveKey(
      { name: "HKDF", hash: "SHA-256", salt: new Uint8Array(32), info: text("memuki prf handoff") },
      hkdf, { name: "AES-GCM", length: 256 }, false, ["encrypt"]);
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const sealed = await crypto.subtle.encrypt({ name: "AES-GCM", iv, additionalData: rawId }, key, output);
    const url = new URL(next);
    url.searchParams.set("prf", toB64(new Uint8Array([...iv, ...new Uint8Array(sealed)])));
    url.searchParams.set("prf_pub", toB64(await crypto.subtle.exportKey("raw", eph.publicKey)));
    url.searchParams.set("prf_cred", toB64(rawId));
    return url.toString();
  } catch (e) {
    // No X25519 in this browser: the app falls back to the recovery key.
    return withPrfError(next, `handoff: ${e.name}: ${e.message}`);
  }
}

// Tells the app why no PRF output came back, for its log.
function withPrfError(next, reason) {
  const url = new URL(next);
  url.searchParams.set("prf_error", reason);
  return url.toString();
}

async function login(base) {
  const { publicKey } = await post(`${base}/begin`);
  publicKey.challenge = fromB64(publicKey.challenge);
  for (const c of publicKey.allowCredentials || []) c.id = fromB64(c.id);
  if (prfKey) publicKey.extensions = { ...publicKey.extensions, prf: await prfEval() };
  const cred = await navigator.credentials.get({ publicKey });
  const r = cred.response;
  const { prf, ...extensions } = cred.getClientExtensionResults();
  const result = await post(`${base}/finish`, {
    id: cred.id, rawId: toB64(cred.rawId), type: cred.type,
    authenticatorAttachment: cred.authenticatorAttachment,
    clientExtensionResults: extensions,
    response: {
      clientDataJSON: toB64(r.clientDataJSON),
      authenticatorData: toB64(r.authenticatorData),
      signature: toB64(r.signature),
      userHandle: r.userHandle ? toB64(r.userHandle) : null,
    },
  });
  return withPrf(cred, prf, result);
}

// The PRF extension input that asks for the key slot secret.
async function prfEval() {
  return { eval: { first: await crypto.subtle.digest("SHA-256", text("memuki key slot")) } };
}

// Adds the PRF secret, sealed, or why there is none, to where the app is
// sent next, when the app asked for it.
async function withPrf(cred, prf, result) {
  if (!prfKey || !result || !result.next) return result;
  const output = prf && prf.results && prf.results.first;
  result.next = output ? await handOffPrf(result.next, cred.rawId, output)
    : withPrfError(result.next, prf ? `no output: ${JSON.stringify(prf)}` : "not supported");
  return result;
}

if (window.PublicKeyCredential) {
  const error = document.getElementById("passkey-error");
  for (const el of document.querySelectorAll("[data-passkey], [data-passkey-only]")) el.hidden = false;
  for (const button of document.querySelectorAll("[data-passkey]")) {
    button.addEventListener("click", async () => {
      error.hidden = true;
      button.disabled = true;
      try {
        const kind = button.dataset.passkey;
        // The app's page posts elsewhere and is told where to go next.
        const base = button.dataset.passkeyBase || `/account/passkey/${kind}`;
        const result = await (kind === "register" || kind === "add" ? register(base) : login(base));
        location.assign(result && result.next ? result.next
          : kind === "add" ? "/account?notice=linked" : kind === "confirm" ? "/account?notice=confirmed" : "/account");
      } catch (e) {
        // Closing the browser's passkey dialog is not an error worth showing.
        if (e.name !== "NotAllowedError" && e.name !== "AbortError") {
          error.textContent = e.message;
          error.hidden = false;
        }
      } finally {
        button.disabled = false;
      }
    });
  }
}
