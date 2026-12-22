# --- Stage 1: Build ---
# BuildKit sets TARGETOS/TARGETARCH from --platform, so the same Dockerfile builds amd64 and arm64.
FROM --platform=$BUILDPLATFORM golang:1.26-alpine@sha256:4d2cf55d41880773be5cf6ad35fbdd53d3555d44e476a7892594482eac973bbe AS builder
ARG TARGETOS TARGETARCH
# Build identity, linked into internal/obs (read by the service at start)
ARG SERVICE_VERSION=dev
ARG SERVICE_COMMIT=unknown

WORKDIR /app

COPY go.mod go.sum ./
RUN go mod download

COPY . .
# declared late on purpose: a new value must not invalidate the dependency layers above (empty = build time not set)
ARG BUILD_TIME
RUN CGO_ENABLED=0 GOOS=${TARGETOS:-linux} GOARCH=${TARGETARCH} go build \
    -trimpath \
    -ldflags="-s -w -X inventory-service/internal/obs.Version=${SERVICE_VERSION} -X inventory-service/internal/obs.Commit=${SERVICE_COMMIT} -X inventory-service/internal/obs.BuildTime=${BUILD_TIME}" \
    -o /inventory-service \
    ./cmd/server

# --- Stage 2: Run ---
FROM alpine:3.24@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf
ARG SERVICE_VERSION=dev
ARG SERVICE_COMMIT=unknown

LABEL org.opencontainers.image.title="inventory-service" \
      org.opencontainers.image.source="https://github.com/platform-boutique/app-inventory-service" \
      org.opencontainers.image.revision="${SERVICE_COMMIT}" \
      org.opencontainers.image.version="${SERVICE_VERSION}" \
      org.opencontainers.image.licenses="Apache-2.0"

# apk upgrade: the pinned base image (Alpine 3.24.4, the newest 3.24 image on 2026-12-04) ships busybox 1.37.0-r31 and
# openssl 3.5.9-r0 with HIGH CVEs (CVE-2026-140044, CVE-2026-107494, CVE-2026-124709) fixed in the package repository.
RUN apk upgrade --no-cache

WORKDIR /app

COPY --from=builder /inventory-service .

ENV GOTRACEBACK=single \
    SERVICE_VERSION=${SERVICE_VERSION} \
    SERVICE_COMMIT=${SERVICE_COMMIT}

# numeric non-root user (no entry in /etc/passwd needed); matches the charts' runAsUser
USER 10001:10001

EXPOSE 8087 9090

HEALTHCHECK --interval=5s --timeout=4s --start-period=10s --retries=3 CMD ["/app/inventory-service", "healthcheck"]

ENTRYPOINT ["/app/inventory-service"]
