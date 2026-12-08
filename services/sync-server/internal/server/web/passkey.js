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
  const cred = await navigator.credentials.create({ publicKey });
  return post(`${base}/finish`, {
    id: cred.id, rawId: toB64(cred.rawId), type: cred.type,
    authenticatorAttachment: cred.authenticatorAttachment,
    clientExtensionResults: cred.getClientExtensionResults(),
    response: {
      clientDataJSON: toB64(cred.response.clientDataJSON),
      attestationObject: toB64(cred.response.attestationObject),
      transports: cred.response.getTransports ? cred.response.getTransports() : [],
    },
  });
}

// The app's X25519 public key, when it wants the passkey's PRF output to
// unlock or add a key slot. The output goes back to the app sealed to that
// key, never to the server, and never readable in the browser's history.
const prfKey = new URLSearchParams(location.search).get("prf_key");
const text = (s) => new TextEncoder().encode(s);

async function handOffPrf(next, rawId, output) {
  try {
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
  } catch {
    return next; // no X25519 in this browser: the app falls back to the recovery key
  }
}

async function login(base) {
  const { publicKey } = await post(`${base}/begin`);
  publicKey.challenge = fromB64(publicKey.challenge);
  for (const c of publicKey.allowCredentials || []) c.id = fromB64(c.id);
  if (prfKey) {
    const salt = await crypto.subtle.digest("SHA-256", text("memuki key slot"));
    publicKey.extensions = { ...publicKey.extensions, prf: { eval: { first: salt } } };
  }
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
  const output = prf && prf.results && prf.results.first;
  if (prfKey && output && result && result.next) result.next = await handOffPrf(result.next, cred.rawId, output);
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
