# syntax=docker/dockerfile:1

# All-in-one Norish image for Unraid Community Applications.
# Bundles four upstream images in one container supervised by s6-overlay:
#   Norish      docker.io/norishapp/norish:latest
#   PostgreSQL  docker.io/library/postgres:17-alpine
#   Valkey      docker.io/valkey/valkey:9-alpine (official Alpine variant of :9)
#   Obscura     docker.io/norishapp/obscura:0.2.7-norish.1
# Only Norish's web port is published; PostgreSQL, Valkey and Obscura listen on
# loopback inside the container.

ARG POSTGRES_IMAGE=docker.io/library/postgres:17-alpine
ARG NORISH_IMAGE=docker.io/norishapp/norish:latest
ARG VALKEY_IMAGE=docker.io/valkey/valkey:9-alpine
ARG OBSCURA_IMAGE=docker.io/norishapp/obscura:0.2.7-norish.1

# ---------------------------------------------------------------------------
# Obscura: copy the distroless runtime (binaries, glibc, OpenSSL, certs) into a
# path-isolated tree and prepare its glibc loader symlink.
# ---------------------------------------------------------------------------
FROM ${OBSCURA_IMAGE} AS obscura

FROM alpine:3.25 AS obscura-fs
ARG TARGETARCH

COPY --from=obscura / /tmp/root

RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) triplet=x86_64-linux-gnu; loader=ld-linux-x86-64.so.2; loader_dir=lib64 ;; \
      arm64) triplet=aarch64-linux-gnu; loader=ld-linux-aarch64.so.1; loader_dir=lib ;; \
      *) echo "Unsupported TARGETARCH=${TARGETARCH} for Obscura" >&2; exit 1 ;; \
    esac; \
    mkdir -p \
      /out/runtime/bin \
      /out/runtime/lib/"${triplet}" \
      /out/runtime/usr/lib/"${triplet}" \
      /out/runtime/etc/ssl/certs \
      /out/runtime/licenses \
      /out/loader-root/"${loader_dir}"; \
    cp -a /tmp/root/obscura /tmp/root/obscura-worker /out/runtime/bin/; \
    cp -a /tmp/root/lib/"${triplet}"/. /out/runtime/lib/"${triplet}"/; \
    cp -a /tmp/root/usr/lib/"${triplet}"/. /out/runtime/usr/lib/"${triplet}"/; \
    cp -a /tmp/root/etc/ssl/certs/ca-certificates.crt /out/runtime/etc/ssl/certs/; \
    cp -a /tmp/root/licenses/obscura /out/runtime/licenses/obscura; \
    ln -s "${triplet}" /out/runtime/lib/current; \
    ln -s "${triplet}" /out/runtime/usr/lib/current; \
    ln -s "/opt/obscura/lib/${triplet}/${loader}" /out/loader-root/"${loader_dir}"/"${loader}"; \
    rm -rf /tmp/root

# ---------------------------------------------------------------------------
# Norish and Valkey: Node runtime/app and Valkey 9 server/CLI from the
# official upstream images.
# ---------------------------------------------------------------------------
FROM ${NORISH_IMAGE} AS norish
FROM ${VALKEY_IMAGE} AS valkey

# ---------------------------------------------------------------------------
# Runtime: PostgreSQL 17 Alpine base (official image) plus Node app, Valkey,
# Obscura and s6-overlay.
# ---------------------------------------------------------------------------
FROM ${POSTGRES_IMAGE}

ARG TARGETARCH
ARG S6_OVERLAY_VERSION=3.2.1.0

LABEL org.opencontainers.image.title="norish-aio" \
      org.opencontainers.image.description="Norish recipe manager with PostgreSQL, Valkey and Obscura in one container." \
      org.opencontainers.image.source="https://github.com/CatalinGB/unraid-community-apps" \
      org.opencontainers.image.url="https://norish.dev" \
      org.opencontainers.image.licenses="AGPL-3.0-or-later AND Apache-2.0"

ENV S6_BEHAVIOUR_IF_STAGE2_FAILS=2 \
    S6_CMD_WAIT_FOR_SERVICES_MAXTIME=300000 \
    NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1

# Runtime dependencies mirrored from the upstream Norish image, the musl
# libraries Valkey needs, GNU tar/xz for s6-overlay, and the Valkey service
# account (999:1000, matching the official image).
RUN set -eux; \
    apk add --no-cache \
      bash \
      ca-certificates \
      curl \
      ffmpeg \
      libatomic \
      libc6-compat \
      libcrypto3 \
      libgcc \
      libssl3 \
      libstdc++ \
      su-exec \
      tar \
      xz; \
    addgroup -S -g 1000 valkey; \
    adduser -S -D -H -u 999 -G valkey -h /config/valkey -s /bin/sh valkey; \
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

COPY --from=obscura-fs /out/runtime/ /opt/obscura/
COPY --from=obscura-fs /out/loader-root/ /
COPY --from=obscura /licenses/obscura /licenses/obscura
COPY --from=valkey /usr/local/bin/valkey-server /usr/local/bin/valkey-server
COPY --from=valkey /usr/local/bin/valkey-cli /usr/local/bin/valkey-cli
COPY --from=norish /usr/local/bin/node /usr/local/bin/node
COPY --from=norish /app /app

COPY rootfs/ /

# Verify the copied Valkey binary starts and runs Lua scripts, set script
# permissions, and create the /config mount point. All persistent directories
# are created and owned at runtime by /etc/norish-aio/init.sh.
# The ARM64-COW-BUG ignore flag is only for this ephemeral build-time smoke
# test: QEMU's arm64 emulation trips that kernel check, while runtime keeps the
# default check.
RUN set -eux; \
    tmp="$(mktemp -d)"; \
    valkey-server --port 0 --unixsocket "$tmp/valkey.sock" --save "" --appendonly no --dir "$tmp" --daemonize yes --ignore-warnings ARM64-COW-BUG; \
    i=0; \
    until valkey-cli -s "$tmp/valkey.sock" ping >/dev/null 2>&1; do \
      i=$((i + 1)); \
      [ "$i" -le 50 ] || { echo "Valkey failed to start in build check" >&2; exit 1; }; \
      sleep 0.1; \
    done; \
    [ "$(valkey-cli -s "$tmp/valkey.sock" EVAL 'return 1+1' 0)" = "2" ]; \
    valkey-cli -s "$tmp/valkey.sock" shutdown nosave >/dev/null 2>&1 || true; \
    rm -rf "$tmp"; \
    find /etc/s6-overlay/s6-rc.d -type f \( -name run -o -name up \) -exec chmod 755 {} +; \
    chmod 755 /etc/norish-aio/init.sh /etc/norish-aio/postgres-sync.sh; \
    chmod 644 /etc/norish-aio/common.sh /etc/norish-aio/validate.sh /etc/norish-aio/setup.sh /etc/norish-aio/valkey.conf; \
    mkdir -p /config; \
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
