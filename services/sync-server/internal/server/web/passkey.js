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

async function login(base) {
  const { publicKey } = await post(`${base}/begin`);
  publicKey.challenge = fromB64(publicKey.challenge);
  for (const c of publicKey.allowCredentials || []) c.id = fromB64(c.id);
  const cred = await navigator.credentials.get({ publicKey });
  const r = cred.response;
  return post(`${base}/finish`, {
    id: cred.id, rawId: toB64(cred.rawId), type: cred.type,
    authenticatorAttachment: cred.authenticatorAttachment,
    clientExtensionResults: cred.getClientExtensionResults(),
    response: {
      clientDataJSON: toB64(r.clientDataJSON),
      authenticatorData: toB64(r.authenticatorData),
      signature: toB64(r.signature),
      userHandle: r.userHandle ? toB64(r.userHandle) : null,
    },
  });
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
