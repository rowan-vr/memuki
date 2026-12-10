package server

import (
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"net/http"
	"strings"

	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

// The official Memuki app, which may use this server's passkeys through the
// system passkey API once the server says so in the association files.
const (
	appleAppID     = "N44K73PN5Y.net.memuki.memuki"
	androidPackage = "net.memuki.memuki"
)

// androidCerts are the SHA-256 fingerprints of the certificates Android
// builds of the app are signed with: Play app signing, upload, and the
// maintainer's debug key.
var androidCerts = []string{
	"1A:CF:92:22:6B:9F:E6:91:B7:E0:2F:83:6A:D7:16:C4:A5:3C:CF:C5:95:A3:08:B9:83:DB:50:19:54:3F:DA:F9",
	"21:37:90:91:48:C9:BB:94:06:B7:21:9C:56:EC:32:8D:A8:7B:22:70:04:BF:8D:58:E7:2E:49:37:C5:1A:77:8D",
	"68:FF:F3:74:0E:DB:21:6C:AF:3C:F5:EF:5C:CD:A6:E2:E2:4B:E5:7A:AB:73:80:D2:16:51:2B:03:B1:63:17:FD",
}

// AppOrigins are the WebAuthn origins of the official app's passkey
// ceremonies for rpID: iOS reports the RP ID as an https origin, Android the
// hash of the signing certificate.
func AppOrigins(rpID string) []string {
	origins := []string{"https://" + rpID}
	for _, c := range androidCerts {
		b, _ := hex.DecodeString(strings.ReplaceAll(c, ":", ""))
		origins = append(origins, "android:apk-key-hash:"+base64.RawURLEncoding.EncodeToString(b))
	}
	return origins
}

func (s *server) routeNativePasskey(mux *http.ServeMux) {
	if s.opts.Passkeys == nil || !s.opts.AppAssociation {
		return
	}
	mux.HandleFunc("GET /.well-known/apple-app-site-association", appleAssociation)
	mux.HandleFunc("GET /.well-known/assetlinks.json", androidAssociation)
	mux.HandleFunc("POST /v1/auth/passkey/begin", s.nativePasskeyBegin)
	mux.HandleFunc("POST /v1/auth/passkey/finish", s.nativePasskeyFinish)
}

func appleAssociation(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{"webcredentials": map[string]any{"apps": []string{appleAppID}}})
}

func androidAssociation(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode([]map[string]any{{
		"relation": []string{"delegate_permission/common.get_login_creds"},
		"target":   map[string]any{"namespace": "android_app", "package_name": androidPackage, "sha256_cert_fingerprints": androidCerts},
	}})
}

// nativePasskeyBegin starts a ceremony as the browser page's begin does, for
// an app with a system passkey API, and keeps it under a ceremony ID instead
// of a cookie.
func (s *server) nativePasskeyBegin(w http.ResponseWriter, r *http.Request) {
	var req syncpb.PasskeyBeginRequest
	if !readProto(w, r, &req) {
		return
	}
	if len(req.GetCodeChallenge()) != 43 {
		http.Error(w, "code_challenge is not an S256 challenge", http.StatusBadRequest)
		return
	}
	h := passkeyHandoff{Mode: req.GetMode()}
	h.App.Challenge = req.GetCodeChallenge()
	switch h.Mode {
	case modeSignIn, modeCreate:
	case modeConfirm, modeAdd:
		var ok bool
		if h.Account, ok = s.takeTicket(r, h.Mode, req.GetTicket()); !ok {
			http.Error(w, "ticket expired", http.StatusUnauthorized)
			return
		}
	default:
		http.Error(w, "unknown mode", http.StatusBadRequest)
		return
	}
	options, ok := s.passkeyOptions(w, r, &h)
	if !ok {
		return
	}
	data, _ := json.Marshal(h)
	ceremony, err := s.accounts.SaveChallenge(r.Context(), data)
	if err != nil {
		internalError(w, r, err)
		return
	}
	optionsJSON, _ := json.Marshal(options)
	writeProto(w, &syncpb.PasskeyBegin{Ceremony: ceremony, OptionsJson: string(optionsJSON)})
}

// nativePasskeyFinish checks the credential in the body against the ceremony
// and answers with a code for the account it proves. A ceremony is used up
// either way; the app begins again to retry.
func (s *server) nativePasskeyFinish(w http.ResponseWriter, r *http.Request) {
	data, err := s.accounts.TakeChallenge(r.Context(), r.URL.Query().Get("ceremony"))
	var h passkeyHandoff
	if err == nil {
		err = json.Unmarshal(data, &h)
	}
	if err != nil || h.Session == nil {
		passkeyError(w, "This took too long. Please try again.")
		return
	}
	account, message, err := s.finishAppPasskey(r, h, *h.Session)
	if err != nil {
		internalError(w, r, err)
		return
	}
	if message != "" {
		passkeyError(w, message)
		return
	}
	code, err := s.appCode(r, account, h.App.Challenge)
	if err != nil {
		internalError(w, r, err)
		return
	}
	writeProto(w, &syncpb.PasskeyCode{Code: code})
}
