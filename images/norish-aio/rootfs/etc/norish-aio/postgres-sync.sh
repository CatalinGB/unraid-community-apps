#!/command/with-contenv bash
# shellcheck shell=bash
# Wait for PostgreSQL, then make sure the superuser password matches the
# current POSTGRES_PASSWORD. The official postgres entrypoint only applies
# POSTGRES_PASSWORD on first initialization; this lets Unraid users change the
# template password later and have Norish's connection keep working.
set -Eeuo pipefail

source /etc/norish-aio/common.sh

: "${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is required}"

db_authenticates() {
	PGPASSWORD="${POSTGRES_PASSWORD}" s6-setuidgid postgres \
		psql -h "${NORISH_DB_HOST}" -p "${NORISH_DB_PORT}" -U "${NORISH_DB_USER}" \
		-d "${NORISH_DB_NAME}" -Atqc 'SELECT 1' >/dev/null 2>&1
}

ready=0
for _ in $(seq 1 180); do
	if s6-setuidgid postgres pg_isready -h "${NORISH_DB_HOST}" -p "${NORISH_DB_PORT}" \
		-U "${NORISH_DB_USER}" >/dev/null 2>&1; then
		ready=1
		break
	fi
	sleep 1
done

if [[ "${ready}" -ne 1 ]]; then
	aio_log postgres-sync "ERROR: PostgreSQL did not become ready on ${NORISH_DB_HOST}:${NORISH_DB_PORT} within 180 seconds"
	exit 1
fi

# Can Norish's credentials already authenticate over TCP? If so, nothing to do.
if db_authenticates; then
	aio_log postgres-sync "PostgreSQL is ready and the configured password authenticates"
	exit 0
fi

aio_log postgres-sync "Configured password does not authenticate yet; updating the ${NORISH_DB_USER} role password via local socket"
# Local socket authentication is trust by default for the postgres image's
# initdb; use psql's variable interpolation so any password characters are
# quoted safely as an SQL literal.
s6-setuidgid postgres psql -h /run/postgresql -p "${NORISH_DB_PORT}" -U "${NORISH_DB_USER}" -d postgres \
	-v ON_ERROR_STOP=1 -v role="${NORISH_DB_USER}" -v pw="${POSTGRES_PASSWORD}" >/dev/null <<'SQL'
ALTER ROLE :"role" WITH PASSWORD :'pw';
SQL

for _ in $(seq 1 20); do
	if db_authenticates; then
		aio_log postgres-sync "PostgreSQL password synchronized"
		exit 0
	fi
	sleep 1
done

aio_log postgres-sync "ERROR: PostgreSQL still rejects the configured password for database ${NORISH_DB_NAME}"
exit 1
