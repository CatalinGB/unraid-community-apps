# shellcheck shell=bash
# Validation of required settings and optional MASTER_KEY for norish-aio.

fail() {
	aio_log norish-aio-init "ERROR: $*"
	exit 64
}

validate_settings() {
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

	validate_auth_url
	validate_master_key
	validate_ids
}

validate_auth_url() {
	if ! node -e '
		const raw = process.argv[1];
		if (!/^https?:\/\/[^/?#]+$/i.test(raw)) process.exit(1);
		let url;
		try { url = new URL(raw); } catch { process.exit(1); }
		if (url.protocol !== "http:" && url.protocol !== "https:") process.exit(1);
		if (url.username || url.password) process.exit(1);
		if (url.pathname !== "/" || url.search || url.hash) process.exit(1);
	' "${AUTH_URL}"; then
		fail "AUTH_URL must be a valid http(s) URL with no path or trailing slash, e.g. http://192.168.1.10:3000 or https://recipes.example.com (got: ${AUTH_URL})"
	fi
}

validate_master_key() {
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
}

validate_ids() {
	if [[ ! "${PUID}" =~ ^[1-9][0-9]*$ ]]; then
		fail "PUID must be a positive numeric UID (not 0); got '${PUID}'"
	fi
	if [[ ! "${PGID}" =~ ^[1-9][0-9]*$ ]]; then
		fail "PGID must be a positive numeric GID (not 0); got '${PGID}'"
	fi
}
