# shellcheck shell=bash
# Shared defaults and helpers for norish-aio runtime scripts.

: "${PUID:=99}"
: "${PGID:=100}"

# Bundled service endpoints (loopback only inside the container).
NORISH_DB_HOST=127.0.0.1
NORISH_DB_PORT=5432
NORISH_DB_NAME=norish
NORISH_DB_USER=postgres

aio_log() {
	local tag="$1"
	shift
	printf '%s [%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${tag}" "$*" >&2
}
