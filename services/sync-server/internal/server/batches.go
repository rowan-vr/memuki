package server

import (
	"errors"
	"io"
	"net/http"
	"strconv"

	"github.com/google/uuid"
	"google.golang.org/protobuf/proto"

	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/batches"
	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

func (s *server) routeBatches(mux *http.ServeMux) {
	mux.HandleFunc("GET /v1/collections", s.authed(s.collections))
	mux.HandleFunc("POST /v1/collections/{id}/batches", s.authed(s.push))
	mux.HandleFunc("GET /v1/collections/{id}/batches", s.authed(s.pull))
	mux.HandleFunc("DELETE /v1/collections/{id}", s.authed(s.deleteCollection))
}

// batchError answers the store's errors that are the client's to handle.
func batchError(w http.ResponseWriter, r *http.Request, err error) {
	switch {
	case errors.Is(err, batches.ErrNotFound):
		http.Error(w, "no such collection", http.StatusNotFound)
	case errors.Is(err, batches.ErrSignedOut):
		w.Header().Set("WWW-Authenticate", "Bearer")
		http.Error(w, "sign in again", http.StatusUnauthorized)
	case errors.Is(err, batches.ErrQuota):
		http.Error(w, "storage quota reached", http.StatusInsufficientStorage)
	default:
		internalError(w, r, err)
	}
}

func (s *server) push(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	collection, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		http.Error(w, "no such collection", http.StatusNotFound)
		return
	}
	// Room for the data plus the batch ID and field headers.
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, batches.MaxBatch+1024))
	if _, tooBig := errors.AsType[*http.MaxBytesError](err); tooBig {
		http.Error(w, "batch too large", http.StatusRequestEntityTooLarge)
		return
	}
	var req syncpb.PushRequest
	if err == nil {
		err = proto.Unmarshal(body, &req)
	}
	id, idErr := uuid.Parse(req.GetBatchId())
	if err != nil || idErr != nil {
		http.Error(w, "malformed request", http.StatusBadRequest)
		return
	}
	if len(req.GetData()) > batches.MaxBatch {
		http.Error(w, "batch too large", http.StatusRequestEntityTooLarge)
		return
	}
	seq, err := s.batches.Push(r.Context(), c.Account(), c.Device, collection.String(), id.String(), req.GetData())
	if err != nil {
		batchError(w, r, err)
		return
	}
	writeProto(w, &syncpb.PushResponse{Seq: uint64(seq)})
}

func (s *server) pull(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	collection, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		http.Error(w, "no such collection", http.StatusNotFound)
		return
	}
	var after int64
	if v := r.URL.Query().Get("after"); v != "" {
		if after, err = strconv.ParseInt(v, 10, 64); err != nil || after < 0 {
			http.Error(w, "after must be a sequence number", http.StatusBadRequest)
			return
		}
	}
	list, more, err := s.batches.Pull(r.Context(), c.Account(), c.Device, collection.String(), after)
	if err != nil {
		batchError(w, r, err)
		return
	}
	page := &syncpb.BatchPage{More: more}
	for _, b := range list {
		page.Batches = append(page.Batches, &syncpb.Batch{Seq: uint64(b.Seq), BatchId: b.ID, Data: b.Data})
	}
	writeProto(w, page)
}

func (s *server) collections(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	list, err := s.batches.Collections(r.Context(), c.Account(), c.Device)
	if err != nil {
		batchError(w, r, err)
		return
	}
	res := &syncpb.CollectionList{}
	for _, col := range list {
		res.Collections = append(res.Collections, &syncpb.Collection{Id: col.ID, Seq: uint64(col.Seq), Bytes: uint64(col.Bytes), WrappedKey: col.WrappedKey})
	}
	writeProto(w, res)
}

func (s *server) deleteCollection(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	collection, err := uuid.Parse(r.PathValue("id"))
	if err == nil {
		err = s.batches.Delete(r.Context(), c.Account(), c.Device, collection.String())
	} else {
		err = batches.ErrNotFound
	}
	if err != nil {
		batchError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// webDeleteCollection deletes a collection from the account page, after the
// browser has recently confirmed it's the owner.
func (s *server) webDeleteCollection(w http.ResponseWriter, r *http.Request) {
	session, ok := s.changeSession(w, r)
	if !ok {
		return
	}
	err := batches.ErrNotFound
	if collection, parseErr := uuid.Parse(r.PathValue("id")); parseErr == nil {
		err = s.batches.Delete(r.Context(), session.Account, session.Device, collection.String())
	}
	switch {
	case err == nil:
		notice(w, r, "collection-deleted")
	case errors.Is(err, batches.ErrNotFound), errors.Is(err, batches.ErrSignedOut):
		http.Redirect(w, r, "/account", http.StatusSeeOther)
	default:
		internalError(w, r, err)
	}
}
