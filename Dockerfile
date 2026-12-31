# Authelia mit aktuellem Go und aktuellen Go-Modulen (github.com/authelia/authelia).
#
# Unterschiede zum offiziellen Image authelia/authelia:
#   - nur das Binary ist neu gebaut: gleicher Quellstand, neueres Go, neuere Module
#   - Oberfläche (public_html) und Laufzeit-Image unverändert vom Hersteller
#
# Versionswechsel: UPSTREAM_TAG, UPSTREAM_COMMIT, HTML_SHA256 und die
# letzte FROM-Zeile gemeinsam anpassen. Ein Versatz bricht den Build ab.

ARG UPSTREAM_TAG=v4.39.28
ARG UPSTREAM_COMMIT=8da42b2348b0351c6284a2940a9c5eec3d4cd3fd

FROM golang:1.27.5-bookworm@sha256:d545147393d9f53226bb60624f0f53a6173493c9d3eb456ec800e15b9152036e AS build
ARG UPSTREAM_TAG
ARG UPSTREAM_COMMIT
ARG HTML_SHA256=2009c5f499f92179c0b4c8a3185a8bc4f3e1666d169818d382242103c09a380f
ENV GOTOOLCHAIN=local GOFLAGS=-mod=mod
WORKDIR /src

# Tag holen und gegen den erwarteten Commit prüfen: ein verschobener Tag bricht den Build ab.
RUN git clone -q --depth 1 --branch "$UPSTREAM_TAG" https://github.com/authelia/authelia.git . \
    && test "$(git rev-parse HEAD)" = "$UPSTREAM_COMMIT"

# Fertige Oberfläche aus dem Release, per Prüfsumme festgelegt.
RUN curl -fsSL -o /tmp/html.tgz "https://github.com/authelia/authelia/releases/download/${UPSTREAM_TAG}/authelia-${UPSTREAM_TAG}-public_html.tar.gz" \
    && echo "${HTML_SHA256}  /tmp/html.tgz" | sha256sum -c - \
    && rm -rf internal/server/public_html \
    && tar -xzf /tmp/html.tgz -C internal/server \
    && test -s internal/server/public_html/index.html

# Module mit Sicherheitsfixes. Stände wie im Upstream-Zweig master (31.12.2026).
RUN go mod edit -toolchain=none -dropreplace=golang.org/x/net \
    && go get golang.org/x/net@v0.65.0 golang.org/x/crypto@v0.62.0 golang.org/x/text@v0.45.0 \
              golang.org/x/sys@v0.51.0 golang.org/x/term@v0.49.0 golang.org/x/sync@v0.25.0 \
              github.com/klauspost/compress@v1.21.0 \
    && go mod download && go mod verify

# Schalter wie im Hersteller-Build (.goreleaser.yml, linux/glibc).
RUN CGO_ENABLED=1 \
    CGO_CFLAGS="-O2 -pipe -fno-plt -fstack-protector-strong" \
    CGO_CPPFLAGS="-D_FORTIFY_SOURCE=3" \
    CGO_LDFLAGS="-Wl,-O1,-sort-common,-as-needed,-z,relro,-z,now" \
    go build -trimpath -buildmode=pie -o /out/authelia -ldflags "-linkmode=external -s -w \
      -X 'github.com/authelia/authelia/v4/internal/utils.BuildTag=${UPSTREAM_TAG}' \
      -X 'github.com/authelia/authelia/v4/internal/utils.BuildCommit=${UPSTREAM_COMMIT}' \
      -X 'github.com/authelia/authelia/v4/internal/utils.BuildBranch=${UPSTREAM_TAG}' \
      -X 'github.com/authelia/authelia/v4/internal/utils.BuildState=tagged clean' \
      -X 'github.com/authelia/authelia/v4/internal/utils.BuildExtra=hardened'" ./cmd/authelia

FROM authelia/authelia:4.39.28@sha256:bd97cff4fcbf715b5ff1f9ae286afbe6033afce385302520b0368122d43a6f54
ARG UPSTREAM_TAG
ARG UPSTREAM_COMMIT
LABEL org.opencontainers.image.title="authelia-hardened" \
      org.opencontainers.image.description="Authelia, mit aktuellem Go und aktuellen Modulen neu gebaut (inoffiziell)" \
      org.opencontainers.image.source="https://github.com/KnevS/authelia-hardened" \
      org.opencontainers.image.url="https://github.com/KnevS/authelia-hardened" \
      org.opencontainers.image.version="${UPSTREAM_TAG}" \
      org.opencontainers.image.revision="${UPSTREAM_COMMIT}" \
      org.opencontainers.image.licenses="Apache-2.0"
COPY --from=build /out/authelia /app/authelia
