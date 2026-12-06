#!/usr/bin/env bash
set -Eeuo pipefail

BASE="${DEPLOY_BASE:?DEPLOY_BASE is required}"
WEBROOT="${WEBROOT:?WEBROOT is required}"
PHP_BIN="${PHP_BIN:-/usr/bin/php-8.5}"
HEALTH_URL="${HEALTH_URL:?HEALTH_URL is required}"

BACKUP_SCRIPT="$BASE/backup-database.sh"
PREPARE_SCRIPT="$BASE/deploy-release.sh"
ROLLBACK_SCRIPT="$BASE/rollback-release.sh"
RELEASES="$BASE/releases"
CURRENT="$BASE/current"
LOCK_FILE="$BASE/deploy.lock"

error() {
    echo "ERROR: $*" >&2
    exit 1
}

if [[ $# -ne 1 ]]; then
    error "Usage: deploy-production.sh RELEASE_ID"
fi

RELEASE_ID="$1"

[[ "$RELEASE_ID" =~ ^[A-Za-z0-9._-]+$ ]] ||
    error "Invalid release identifier."

[[ "$RELEASE_ID" != "." && "$RELEASE_ID" != ".." ]] ||
    error "Invalid release identifier."

RELEASE_DIR="$RELEASES/$RELEASE_ID"
STAGING_DIR="$BASE/staging/$RELEASE_ID/public-assets"
PUBLIC_DIRS=(
    "assets"
    "excursions"
    "images"
    "private"
    "ressources"
)

# Validate deployment configuration.
: "${DB_HOST:?DB_HOST is required}"
: "${DB_PASSWORD:?DB_PASSWORD is required}"

[[ -d "$RELEASE_DIR" ]] ||
    error "Release directory does not exist."

[[ -f "$RELEASE_DIR/artisan" ]] ||
    error "Release is missing artisan."

[[ -f "$RELEASE_DIR/composer.json" ]] ||
    error "Release is missing composer.json."

[[ -d "$STAGING_DIR" ]] ||
    error "Public assets staging directory is missing."

for dir in "${PUBLIC_DIRS[@]}"; do
    [[ -d "$STAGING_DIR/$dir" ]] ||
        error "Staged public directory is missing: $dir"

    [[ -d "$WEBROOT/$dir" ]] ||
        error "Public webroot directory is missing: $dir"
done

[[ -f "$BASE/shared/.env" ]] ||
    error "Shared environment file is missing."

[[ -d "$BASE/shared/storage" ]] ||
    error "Shared storage directory is missing."

[[ -L "$CURRENT" ]] ||
    error "Current release is not a symbolic link."

[[ -x "$PHP_BIN" ]] ||
    error "PHP executable not found."

for script in "$BACKUP_SCRIPT" "$PREPARE_SCRIPT" "$ROLLBACK_SCRIPT"; do
    [[ -f "$script" ]] || error "Required script is missing: $(basename "$script")"
done

command -v flock >/dev/null 2>&1 ||
    error "flock is not available."

command -v curl >/dev/null 2>&1 ||
    error "curl is not available."

command -v rsync >/dev/null 2>&1 ||
    error "rsync is not available."

# Acquire the deployment lock.
exec 9>"$LOCK_FILE"

if ! flock -n 9; then
    error "Another deployment or rollback is already running."
fi

# Determine the currently active release.
PREVIOUS_TARGET="$(readlink "$CURRENT")"

if [[ ! "$PREVIOUS_TARGET" =~ ^releases/([A-Za-z0-9._-]+)$ ]]; then
    error "Current symlink has an unexpected target."
fi

PREVIOUS_RELEASE_ID="${BASH_REMATCH[1]}"

[[ -e "$RELEASES/$PREVIOUS_RELEASE_ID" ]] ||
    error "Current release target does not exist."

[[ "$RELEASE_ID" != "$PREVIOUS_RELEASE_ID" ]] ||
    error "Requested release is already active."

TEMP_LINK=""
cleanup() {
    if [[ -n "$TEMP_LINK" && -L "$TEMP_LINK" ]]; then
        rm -f "$TEMP_LINK"
    fi
}
handle_unexpected_error() {
    local status=$?
    local line="${BASH_LINENO[0]:-unknown}"

    trap - ERR

    echo "ERROR: Unexpected deployment failure at line $line." >&2

    if [[ "${ACTIVATED:-0}" -eq 1 &&
          "${DEPLOYMENT_SUCCESS:-0}" -eq 0 ]]; then

        echo "Attempting automatic rollback..." >&2

        if ! DEPLOY_LOCK_HELD=1 bash "$ROLLBACK_SCRIPT" "$PREVIOUS_RELEASE_ID"; then
            echo "CRITICAL: Automatic rollback failed." >&2
            echo "Manual intervention is required." >&2
        fi
    fi

    exit "$status"
}
trap cleanup EXIT

export DEPLOY_BASE="$BASE"
export WEBROOT
export PHP_BIN
export RELEASE_ID
export DB_HOST
export DB_PASSWORD

echo "Starting production deployment..."
echo "Previous release: $PREVIOUS_RELEASE_ID"
echo "New release: $RELEASE_ID"


echo "Creating database backup..."

export AUTOLOAD="$CURRENT/vendor/autoload.php"
bash "$BACKUP_SCRIPT"


echo "Preparing new release..."

DEPLOY_LOCK_HELD=1 bash "$PREPARE_SCRIPT"


echo "Running database migrations..."

"$PHP_BIN" "$RELEASE_DIR/artisan" migrate --force --no-interaction


echo "Publishing public directories..."

for dir in "${PUBLIC_DIRS[@]}"; do
    rsync -a --delete \
        "$STAGING_DIR/$dir/" \
        "$WEBROOT/$dir/"
done


echo "Activating new release..."

ACTIVATED=0
DEPLOYMENT_SUCCESS=0
trap 'handle_unexpected_error' ERR

TEMP_LINK="$BASE/current.new.$$"
ln -s "releases/$RELEASE_ID" "$TEMP_LINK"
mv -Tf "$TEMP_LINK" "$CURRENT"
TEMP_LINK=""
ACTIVATED=1

if [[ "$(readlink "$CURRENT")" != "releases/$RELEASE_ID" ]]; then
    error "New release activation could not be verified."
fi


echo "Checking application health..."

HEALTH_OK=0

for attempt in 1 2 3; do
    if curl -4 -fsS --max-time 15 -o /dev/null "$HEALTH_URL"; then
        HEALTH_OK=1
        break
    fi

    echo "Health check attempt $attempt failed."
    sleep 2
done


if [[ "$HEALTH_OK" -ne 1 ]]; then
    echo "ERROR: New release failed the health check." >&2
    echo "Rolling back to the previous release..." >&2

    if ! DEPLOY_LOCK_HELD=1 bash "$ROLLBACK_SCRIPT" "$PREVIOUS_RELEASE_ID"; then
        echo "CRITICAL: Automatic rollback failed." >&2
        echo "Manual intervention is required." >&2
    fi

    exit 1
fi

DEPLOYMENT_SUCCESS=1

echo "Production deployment completed successfully."
echo "Active release: $RELEASE_ID"
