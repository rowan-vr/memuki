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
	mux.HandleFunc("GET /v1/collections/{id}/snapshot", s.authed(s.snapshot))
	mux.HandleFunc("POST /v1/collections/{id}/snapshot", s.authed(s.commitSnapshot))
	mux.HandleFunc("GET /v1/collections/{id}/snapshot/{upload}/{index}", s.authed(s.chunk))
	mux.HandleFunc("PUT /v1/collections/{id}/snapshot/{upload}/{index}", s.authed(s.putChunk))
	mux.HandleFunc("GET /v1/collections/{id}/media", s.authed(s.mediaList))
	mux.HandleFunc("GET /v1/collections/{id}/media/{object}", s.authed(s.media))
	mux.HandleFunc("POST /v1/collections/{id}/media/{object}", s.authed(s.commitMedia))
	mux.HandleFunc("DELETE /v1/collections/{id}/media/{object}", s.authed(s.deleteMedia))
	mux.HandleFunc("GET /v1/collections/{id}/media/{object}/{index}", s.authed(s.mediaChunk))
	mux.HandleFunc("PUT /v1/collections/{id}/media/{object}/{index}", s.authed(s.putMediaChunk))
}

// maxChunks bounds a snapshot to 4 GiB of 1 MiB chunks.
const maxChunks = 4096

// chunkPath parses a snapshot chunk's collection, upload and index.
func chunkPath(r *http.Request) (collection, upload uuid.UUID, index int, ok bool) {
	collection, err1 := uuid.Parse(r.PathValue("id"))
	upload, err2 := uuid.Parse(r.PathValue("upload"))
	index, err3 := strconv.Atoi(r.PathValue("index"))
	return collection, upload, index, err1 == nil && err2 == nil && err3 == nil && index >= 0 && index < maxChunks
}

func (s *server) putChunk(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	collection, upload, index, ok := chunkPath(r)
	if !ok {
		http.Error(w, "no such collection", http.StatusNotFound)
		return
	}
	data, err := io.ReadAll(http.MaxBytesReader(w, r.Body, batches.MaxBatch))
	if _, tooBig := errors.AsType[*http.MaxBytesError](err); tooBig {
		http.Error(w, "chunk too large", http.StatusRequestEntityTooLarge)
		return
	}
	if err != nil || len(data) == 0 {
		http.Error(w, "malformed request", http.StatusBadRequest)
		return
	}
	if err := s.batches.PutChunk(r.Context(), c.Account(), c.Device, collection.String(), upload.String(), index, data); err != nil {
		batchError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *server) commitSnapshot(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	collection, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		http.Error(w, "no such collection", http.StatusNotFound)
		return
	}
	var req syncpb.SnapshotCommit
	if !readProto(w, r, &req) {
		return
	}
	upload, err := uuid.Parse(req.GetUploadId())
	if err != nil || req.GetSeq() == 0 || req.GetChunks() == 0 || req.GetChunks() > maxChunks {
		http.Error(w, "malformed request", http.StatusBadRequest)
		return
	}
	err = s.batches.CommitSnapshot(r.Context(), c.Account(), c.Device, collection.String(), upload.String(),
		int64(req.GetSeq()), int(req.GetChunks()))
	if err != nil {
		batchError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *server) snapshot(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	collection, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		http.Error(w, "no such collection", http.StatusNotFound)
		return
	}
	snap, err := s.batches.Snapshot(r.Context(), c.Account(), c.Device, collection.String())
	if err != nil {
		batchError(w, r, err)
		return
	}
	writeProto(w, &syncpb.Snapshot{UploadId: snap.UploadID, Seq: uint64(snap.Seq), Chunks: uint32(snap.Chunks), Bytes: uint64(snap.Bytes)})
}

func (s *server) chunk(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	collection, upload, index, ok := chunkPath(r)
	if !ok {
		http.Error(w, "no such snapshot", http.StatusNotFound)
		return
	}
	data, err := s.batches.Chunk(r.Context(), c.Account(), c.Device, collection.String(), upload.String(), index)
	if err != nil {
		batchError(w, r, err)
		return
	}
	w.Header().Set("Content-Type", "application/octet-stream")
	_, _ = w.Write(data)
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
	case errors.Is(err, batches.ErrCompacted):
		http.Error(w, "replaced by a snapshot", http.StatusGone)
	case errors.Is(err, batches.ErrStale):
		http.Error(w, "snapshot incomplete or out of date", http.StatusConflict)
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
		res.Collections = append(res.Collections, &syncpb.Collection{Id: col.ID, Seq: uint64(col.Seq), Bytes: uint64(col.Bytes), WrappedKey: col.WrappedKey,
			SnapshotSeq: uint64(col.SnapshotSeq), SnapshotBytes: uint64(col.SnapshotBytes),
			Epoch: col.Created.UnixMicro(), MediaBytes: uint64(col.MediaBytes)})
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

// mediaIndex parses a media chunk's index; the store checks the IDs.
func mediaIndex(r *http.Request) (int, bool) {
	index, err := strconv.Atoi(r.PathValue("index"))
	return index, err == nil && index >= 0 && index < batches.MaxMediaChunks
}

func (s *server) mediaList(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	// Older clients take every listed file as uploaded: they don't ask.
	staged := r.URL.Query().Get("staged") == "1"
	list, err := s.batches.MediaList(r.Context(), c.Account(), c.Device, r.PathValue("id"), staged)
	if err != nil {
		batchError(w, r, err)
		return
	}
	res := &syncpb.MediaList{}
	for _, o := range list {
		res.Objects = append(res.Objects, mediaObject(o))
	}
	writeProto(w, res)
}

func (s *server) media(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	o, err := s.batches.Media(r.Context(), c.Account(), c.Device, r.PathValue("id"), r.PathValue("object"))
	if err != nil {
		batchError(w, r, err)
		return
	}
	writeProto(w, mediaObject(o))
}

func mediaObject(o batches.MediaObject) *syncpb.MediaObject {
	res := &syncpb.MediaObject{Id: o.ID, Chunks: uint32(o.Chunks), Bytes: uint64(o.Bytes), Committed: o.Chunks > 0}
	for _, i := range o.Staged {
		res.Staged = append(res.Staged, uint32(i))
	}
	return res
}

func (s *server) putMediaChunk(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	index, ok := mediaIndex(r)
	if !ok {
		http.Error(w, "no such media file", http.StatusNotFound)
		return
	}
	data, err := io.ReadAll(http.MaxBytesReader(w, r.Body, batches.MaxBatch))
	if _, tooBig := errors.AsType[*http.MaxBytesError](err); tooBig {
		http.Error(w, "chunk too large", http.StatusRequestEntityTooLarge)
		return
	}
	if err != nil || len(data) == 0 {
		http.Error(w, "malformed request", http.StatusBadRequest)
		return
	}
	if err := s.batches.PutMediaChunk(r.Context(), c.Account(), c.Device, r.PathValue("id"), r.PathValue("object"), index, data); err != nil {
		batchError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *server) commitMedia(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	var req syncpb.MediaCommit
	if !readProto(w, r, &req) {
		return
	}
	if req.GetChunks() == 0 || req.GetChunks() > batches.MaxMediaChunks {
		http.Error(w, "malformed request", http.StatusBadRequest)
		return
	}
	if err := s.batches.CommitMedia(r.Context(), c.Account(), c.Device, r.PathValue("id"), r.PathValue("object"), int(req.GetChunks())); err != nil {
		batchError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *server) mediaChunk(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	index, ok := mediaIndex(r)
	if !ok {
		http.Error(w, "no such media file", http.StatusNotFound)
		return
	}
	data, err := s.batches.MediaChunk(r.Context(), c.Account(), c.Device, r.PathValue("id"), r.PathValue("object"), index)
	if err != nil {
		batchError(w, r, err)
		return
	}
	w.Header().Set("Content-Type", "application/octet-stream")
	_, _ = w.Write(data)
}

func (s *server) deleteMedia(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	if err := s.batches.DeleteMedia(r.Context(), c.Account(), c.Device, r.PathValue("id"), r.PathValue("object")); err != nil {
		batchError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
