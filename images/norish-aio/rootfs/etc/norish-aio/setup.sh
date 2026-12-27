# shellcheck shell=bash
# Runtime account and persistent-directory setup for norish-aio.

prepare_runtime_user() {
	if ! getent group "${PGID}" >/dev/null 2>&1; then
		addgroup -g "${PGID}" norish
	fi
	if ! getent passwd "${PUID}" >/dev/null 2>&1; then
		local group_name
		group_name="$(getent group "${PGID}" | cut -d: -f1)"
		adduser -D -H -u "${PUID}" -G "${group_name}" -h /config/norish -s /bin/sh norish
	fi
}

prepare_directories() {
	mkdir -p /config

	# PostgreSQL: upstream postgres account is uid/gid 70 on Alpine.
	mkdir -p /config/postgres /run/postgresql
	chown postgres:postgres /config/postgres /run/postgresql
	chmod 700 /config/postgres
	chmod 3775 /run/postgresql

	# Valkey: container account valkey (999:1000, matching the official image).
	mkdir -p /config/valkey /run/valkey
	chown -R valkey:valkey /config/valkey /run/valkey
	chmod 770 /config/valkey

	# Norish uploads/runtime directories and Obscura storage. Only recurse when
	# the owner differs (e.g. PUID/PGID changed), so normal starts are fast.
	mkdir -p \
		/config/norish \
		/config/norish/uploads \
		/config/norish/tmp \
		/config/norish/.cache/next \
		/config/norish/.config \
		/config/obscura

	if [[ "$(stat -c %u:%g /config/norish)" != "${PUID}:${PGID}" ]] ||
		[[ "$(stat -c %u:%g /config/norish/uploads)" != "${PUID}:${PGID}" ]]; then
		aio_log norish-aio-init "Setting ownership of /config/norish to ${PUID}:${PGID}"
		chown -R "${PUID}:${PGID}" /config/norish
	fi
	if [[ "$(stat -c %u:%g /config/obscura)" != "${PUID}:${PGID}" ]]; then
		aio_log norish-aio-init "Setting ownership of /config/obscura to ${PUID}:${PGID}"
		chown -R "${PUID}:${PGID}" /config/obscura
	fi
}

ensure_cache_link() {
	# Keep the Next.js image/ISR cache in appdata instead of read-only /app.
	if [[ ! -L /app/apps/web/.next/cache ]]; then
		rm -rf /app/apps/web/.next/cache
		ln -s /config/norish/.cache/next /app/apps/web/.next/cache
	fi
}
