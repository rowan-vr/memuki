# The sync server as a static binary on a minimal, non-root image.
#   docker build -t memuki-sync services/sync-server
# Go 1.27.4
FROM --platform=$BUILDPLATFORM golang:1.27-alpine@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280 AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
# Cross-compiles for the target platform, so multi-arch builds need no emulation.
ARG TARGETOS TARGETARCH
# The release version, passed by release-sync.yml; reported at GET /v1/info.
ARG VERSION=dev
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath \
    -ldflags="-s -w -X github.com/rowan-vr/memuki/services/sync-server/internal/server.Version=$VERSION" \
    -o /memuki-sync ./cmd/memuki-sync
# The media directory, owned by nonroot so a new volume mounted there is too.
RUN mkdir -p /data/media

FROM gcr.io/distroless/static-debian13:nonroot@sha256:8ce6dd87e9823c5b48dcfb2c8604714ccb351ce59607327bcc4957448da279b5
LABEL org.opencontainers.image.source=https://github.com/rowan-vr/memuki
LABEL org.opencontainers.image.description="Memuki sync server"
LABEL org.opencontainers.image.licenses=AGPL-3.0-or-later
COPY --from=build /memuki-sync /memuki-sync
COPY --from=build --chown=nonroot:nonroot /data /data
ENV MEMUKI_MEDIA_DIR=/data/media
USER nonroot:nonroot
EXPOSE 8080
ENTRYPOINT ["/memuki-sync"]
