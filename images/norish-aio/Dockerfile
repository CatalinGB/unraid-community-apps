# syntax=docker/dockerfile:1

# All-in-one Norish image for Unraid Community Applications.
# Bundles Norish (from the upstream image), PostgreSQL 17, Valkey 9 and
# Obscura (from the upstream image) in a single container supervised by s6-overlay.
# Only Norish's web port is published; PostgreSQL, Valkey and Obscura listen on
# loopback inside the container.

ARG POSTGRES_IMAGE=docker.io/library/postgres:17-alpine
ARG NORISH_IMAGE=docker.io/norishapp/norish:latest
ARG OBSCURA_IMAGE=docker.io/norishapp/obscura:0.2.7-norish.1
ARG S6_OVERLAY_VERSION=3.2.1.0

# ---------------------------------------------------------------------------
# Obscura: copy the distroless runtime (binaries, glibc, OpenSSL, certs) into a
# path-isolated tree under /opt/obscura so it cannot interfere with Alpine/musl.
# ---------------------------------------------------------------------------
FROM ${OBSCURA_IMAGE} AS obscura

FROM alpine:3.25 AS obscura-fs
ARG TARGETARCH

COPY --from=obscura / /tmp/root

RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) triplet=x86_64-linux-gnu ;; \
      arm64) triplet=aarch64-linux-gnu ;; \
      *) echo "Unsupported TARGETARCH=${TARGETARCH} for Obscura" >&2; exit 1 ;; \
    esac; \
    mkdir -p /out/bin /out/lib/"${triplet}" /out/usr/lib/"${triplet}" /out/etc/ssl/certs /out/licenses; \
    cp -a /tmp/root/obscura /tmp/root/obscura-worker /out/bin/; \
    cp -a /tmp/root/lib/"${triplet}"/. /out/lib/"${triplet}"/; \
    cp -a /tmp/root/usr/lib/"${triplet}"/. /out/usr/lib/"${triplet}"/; \
    cp -a /tmp/root/etc/ssl/certs/ca-certificates.crt /out/etc/ssl/certs/; \
    cp -a /tmp/root/licenses/obscura /out/licenses/obscura; \
    ln -s "${triplet}" /out/lib/current; \
    ln -s "${triplet}" /out/usr/lib/current; \
    rm -rf /tmp/root

# ---------------------------------------------------------------------------
# Norish: source of the Node runtime and /app tree.
# ---------------------------------------------------------------------------
FROM ${NORISH_IMAGE} AS norish

# ---------------------------------------------------------------------------
# Runtime: PostgreSQL 17 Alpine base, plus Valkey, Node app and Obscura.
# ---------------------------------------------------------------------------
FROM ${POSTGRES_IMAGE}

ARG TARGETARCH
ARG S6_OVERLAY_VERSION

LABEL org.opencontainers.image.title="norish-aio" \
      org.opencontainers.image.description="Norish recipe manager with PostgreSQL 17, Valkey 9 and Obscura in one container." \
      org.opencontainers.image.source="https://github.com/CatalinGB/unraid-community-apps" \
      org.opencontainers.image.url="https://norish.dev" \
      org.opencontainers.image.licenses="AGPL-3.0-or-later AND Apache-2.0"

ENV S6_BEHAVIOUR_IF_STAGE2_FAILS=2 \
    S6_CMD_WAIT_FOR_SERVICES_MAXTIME=300000 \
    NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1

# Runtime dependencies mirrored from the upstream Norish image, plus Valkey 9
# (matching valkey/valkey:9), GNU tar/xz for s6-overlay extraction.
RUN set -eux; \
    apk add --no-cache \
      bash \
      ca-certificates \
      curl \
      ffmpeg \
      libatomic \
      libc6-compat \
      libgcc \
      libstdc++ \
      su-exec \
      tar \
      valkey \
      valkey-cli \
      valkey-lua \
      xz; \
    case "${TARGETARCH}" in \
      amd64) S6_UNAME=x86_64; S6_HASH=8bcbc2cada58426f976b159dcc4e06cbb1454d5f39252b3bb0c778ccf71c9435 ;; \
      arm64) S6_UNAME=aarch64; S6_HASH=c8fd6b1f0380d399422fc986a1e6799f6a287e2cfa24813ad0b6a4fb4fa755cc ;; \
      *) echo "Unsupported TARGETARCH=${TARGETARCH} for s6-overlay" >&2; exit 1 ;; \
    esac; \
    curl -fsSL --retry 3 -o /tmp/s6-overlay-noarch.tar.xz \
      "https://github.com/just-containers/s6-overlay/releases/download/v${S6_OVERLAY_VERSION}/s6-overlay-noarch.tar.xz"; \
    curl -fsSL --retry 3 -o /tmp/s6-overlay-arch.tar.xz \
      "https://github.com/just-containers/s6-overlay/releases/download/v${S6_OVERLAY_VERSION}/s6-overlay-${S6_UNAME}.tar.xz"; \
    echo "42e038a9a00fc0fef70bf0bc42f625a9c14f8ecdfe77d4ad93281edf717e10c5  /tmp/s6-overlay-noarch.tar.xz" | sha256sum -c -; \
    echo "${S6_HASH}  /tmp/s6-overlay-arch.tar.xz" | sha256sum -c -; \
    tar -C / -Jxpf /tmp/s6-overlay-noarch.tar.xz; \
    tar -C / -Jxpf /tmp/s6-overlay-arch.tar.xz; \
    rm -f /tmp/s6-overlay-noarch.tar.xz /tmp/s6-overlay-arch.tar.xz

COPY --from=obscura-fs /out/ /opt/obscura/
COPY --from=obscura /licenses/obscura /licenses/obscura
COPY --from=norish /usr/local/bin/node /usr/local/bin/node
COPY --from=norish /app /app

COPY rootfs/ /

# Architecture-specific glibc loader symlink for Obscura's binaries (and the
# worker it spawns), plus runtime directories and script permissions.
RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) \
        mkdir -p /lib64; \
        ln -sfn /opt/obscura/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2 /lib64/ld-linux-x86-64.so.2; \
        ;; \
      arm64) \
        ln -sfn /opt/obscura/lib/aarch64-linux-gnu/ld-linux-aarch64.so.1 /lib/ld-linux-aarch64.so.1; \
        ;; \
    esac; \
    mkdir -p \
      /config/postgres \
      /config/valkey \
      /config/norish/uploads \
      /config/norish/tmp \
      /config/norish/.cache/next \
      /config/norish/.config \
      /config/obscura \
      /run/postgresql \
      /run/valkey; \
    ln -sfn /config/norish/.cache/next /app/apps/web/.next/cache; \
    find /etc/s6-overlay/s6-rc.d -type f \( -name run -o -name up \) -exec chmod 755 {} +; \
    chmod 755 /etc/norish-aio/init.sh /etc/norish-aio/postgres-sync.sh; \
    chmod 644 /etc/norish-aio/valkey.conf; \
    chmod 700 /config/postgres; \
    chown -R postgres:postgres /config/postgres /run/postgresql; \
    chown -R valkey:valkey /config/valkey; \
    chmod 770 /config/valkey; \
    rm -rf /var/cache/apk/* /tmp/*

WORKDIR /app

EXPOSE 3000
VOLUME ["/config"]
# The upstream postgres base sets STOPSIGNAL SIGINT for its single-server
# entrypoint. s6-overlay expects SIGTERM so it can stop all services in order.
STOPSIGNAL SIGTERM

HEALTHCHECK --interval=30s --timeout=10s --start-period=180s --retries=3 \
  CMD node -e "require('http').get('http://127.0.0.1:3000/api/v1/health/live', r => process.exit(r.statusCode === 200 ? 0 : 1)).on('error', () => process.exit(1))"

ENTRYPOINT ["/init"]
