#!/command/with-contenv bash
# shellcheck shell=bash
# Wait for PostgreSQL, then make sure the superuser password matches the
# current POSTGRES_PASSWORD. The official postgres entrypoint only applies
# POSTGRES_PASSWORD on first initialization; this lets Unraid users change the
# template password later and have Norish's connection keep working.
set -Eeuo pipefail

log() {
	printf '%s [postgres-sync] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >&2
}

: "${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is required}"

ready=0
for _ in $(seq 1 180); do
	if s6-setuidgid postgres pg_isready -h 127.0.0.1 -p 5432 -U postgres >/dev/null 2>&1; then
		ready=1
		break
	fi
	sleep 1
done

if [[ "${ready}" -ne 1 ]]; then
	log "ERROR: PostgreSQL did not become ready on 127.0.0.1:5432 within 180 seconds"
	exit 1
fi

# Can Norish's credentials already authenticate over TCP? If so, nothing to do.
if PGPASSWORD="${POSTGRES_PASSWORD}" s6-setuidgid postgres \
	psql -h 127.0.0.1 -p 5432 -U postgres -d norish -Atqc 'SELECT 1' >/dev/null 2>&1; then
	log "PostgreSQL is ready and the configured password authenticates"
	exit 0
fi

log "Configured password does not authenticate yet; updating the postgres role password via local socket"
# Local socket authentication is trust by default for the postgres image's
# initdb; use psql's variable interpolation so any password characters are
# quoted safely as an SQL literal.
s6-setuidgid postgres psql -h /run/postgresql -p 5432 -U postgres -d postgres \
	-v ON_ERROR_STOP=1 -v pw="${POSTGRES_PASSWORD}" >/dev/null <<'SQL'
ALTER ROLE postgres WITH PASSWORD :'pw';
SQL

for _ in $(seq 1 20); do
	if PGPASSWORD="${POSTGRES_PASSWORD}" s6-setuidgid postgres \
		psql -h 127.0.0.1 -p 5432 -U postgres -d norish -Atqc 'SELECT 1' >/dev/null 2>&1; then
		log "PostgreSQL password synchronized"
		exit 0
	fi
	sleep 1
done

log "ERROR: PostgreSQL still rejects the configured password for database norish"
exit 1
