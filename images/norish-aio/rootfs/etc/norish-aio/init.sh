#!/command/with-contenv bash
# shellcheck shell=bash
# Validate settings, then prepare accounts, appdata directories and cache link.
set -Eeuo pipefail

source /etc/norish-aio/common.sh
source /etc/norish-aio/validate.sh
source /etc/norish-aio/setup.sh

validate_settings
prepare_runtime_user
prepare_directories
ensure_cache_link

aio_log norish-aio-init "Initialization complete (PUID=${PUID}, PGID=${PGID}, AUTH_URL=${AUTH_URL})"
