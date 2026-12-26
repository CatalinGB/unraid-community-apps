#!/command/with-contenv bash
# shellcheck shell=bash
# Validate required settings and prepare persistent directories for norish-aio.
set -Eeuo pipefail

log() {
	printf '%s [norish-aio-init] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >&2
}

fail() {
	log "ERROR: $*"
	exit 64
}

PUID="${PUID:-99}"
PGID="${PGID:-100}"

# --- Required user-provided settings ---------------------------------------
if [[ -z "${OBSCURA_CDP_TOKEN:-}" ]]; then
	fail "OBSCURA_CDP_TOKEN is required. Generate one with: openssl rand -hex 32"
fi
if [[ "$(printf '%s' "${OBSCURA_CDP_TOKEN}" | wc -c | tr -d ' ')" -lt 32 ]]; then
	fail "OBSCURA_CDP_TOKEN must be at least 32 characters. Generate one with: openssl rand -hex 32"
fi

if [[ -z "${POSTGRES_PASSWORD:-}" ]]; then
	fail "POSTGRES_PASSWORD is required. Generate one with: openssl rand -hex 24"
fi

if [[ -z "${AUTH_URL:-}" ]]; then
	fail "AUTH_URL is required. Set it to the URL you use to open Norish, e.g. http://192.168.1.10:3000"
fi

if ! node -e '
	const raw = process.argv[1];
	let url;
	try { url = new URL(raw); } catch { process.exit(1); }
	if (url.protocol !== "http:" && url.protocol !== "https:") process.exit(1);
	if (url.username || url.password) process.exit(1);
	if (url.pathname.replace(/\/$/, "") !== "") process.exit(1);
	if (url.search || url.hash) process.exit(1);
' "${AUTH_URL}"; then
	fail "AUTH_URL must be a valid http(s) URL with no path, e.g. http://192.168.1.10:3000 or https://recipes.example.com (got: ${AUTH_URL})"
fi

if [[ -n "${MASTER_KEY:-}" ]]; then
	if ! node -e '
		const v = process.argv[1];
		if (v.length < 32) process.exit(1);
		if (!/^[A-Za-z0-9+/]+={0,2}$/.test(v)) process.exit(1);
		const bytes = Buffer.from(v, "base64");
		if (bytes.length < 24) process.exit(1);
		if (bytes.toString("base64").replace(/=+$/, "") !== v.replace(/=+$/, "")) process.exit(1);
	' "${MASTER_KEY}"; then
		fail "MASTER_KEY must be standard base64 that decodes to at least 24 bytes (at least 32 characters), such as the output of: openssl rand -base64 32 (or leave it blank to auto-generate one)"
	fi
fi

if [[ ! "${PUID}" =~ ^[0-9]+$ ]] || [[ "${PUID}" -eq 0 ]]; then
	fail "PUID must be a positive numeric UID (not 0); got '${PUID}'"
fi
if [[ ! "${PGID}" =~ ^[0-9]+$ ]] || [[ "${PGID}" -eq 0 ]]; then
	fail "PGID must be a positive numeric GID (not 0); got '${PGID}'"
fi

# --- Unraid PUID/PGID account ----------------------------------------------
if ! getent group "${PGID}" >/dev/null 2>&1; then
	addgroup -g "${PGID}" norish
fi
if ! getent passwd "${PUID}" >/dev/null 2>&1; then
	group_name="$(getent group "${PGID}" | cut -d: -f1)"
	adduser -D -H -u "${PUID}" -G "${group_name}" -h /config/norish -s /bin/sh norish
fi

# --- Persistent directories under /config (appdata) -------------------------
mkdir -p /config

# PostgreSQL: upstream postgres account is uid/gid 70 on Alpine.
mkdir -p /config/postgres /run/postgresql
chown postgres:postgres /config/postgres /run/postgresql
chmod 700 /config/postgres
chmod 3775 /run/postgresql

# Valkey: package account valkey (uid 100, gid 101 on Alpine 3.25).
mkdir -p /config/valkey /run/valkey
chown -R valkey:valkey /config/valkey /run/valkey
chmod 770 /config/valkey

# Norish uploads/runtime directories and Obscura storage. Only recurse when the
# owner differs (e.g. the user changed PUID/PGID), so normal starts are fast.
mkdir -p \
	/config/norish \
	/config/norish/uploads \
	/config/norish/tmp \
	/config/norish/.cache/next \
	/config/norish/.config \
	/config/obscura

if [[ "$(stat -c %u:%g /config/norish)" != "${PUID}:${PGID}" ]] ||
	[[ "$(stat -c %u:%g /config/norish/uploads)" != "${PUID}:${PGID}" ]]; then
	log "Setting ownership of /config/norish to ${PUID}:${PGID}"
	chown -R "${PUID}:${PGID}" /config/norish
fi
if [[ "$(stat -c %u:%g /config/obscura)" != "${PUID}:${PGID}" ]]; then
	log "Setting ownership of /config/obscura to ${PUID}:${PGID}"
	chown -R "${PUID}:${PGID}" /config/obscura
fi

# Ensure the Next.js image/ISR cache writes into appdata instead of read-only /app.
if [[ ! -L /app/apps/web/.next/cache ]]; then
	rm -rf /app/apps/web/.next/cache
	ln -s /config/norish/.cache/next /app/apps/web/.next/cache
fi

log "Initialization complete (PUID=${PUID}, PGID=${PGID}, AUTH_URL=${AUTH_URL})"
