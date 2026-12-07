#!/usr/bin/env bash
set -Eeuo pipefail

BASE="${DEPLOY_BASE:?DEPLOY_BASE is required}"
WEBROOT="${WEBROOT:?WEBROOT is required}"
PHP_BIN="${PHP_BIN:-/usr/bin/php-8.5}"
HEALTH_URL="${HEALTH_URL:?HEALTH_URL is required}"

SCRIPTS_DIR="$BASE/scripts"
BACKUP_SCRIPT="$SCRIPTS_DIR/backup-database.sh"
PREPARE_SCRIPT="$SCRIPTS_DIR/deploy-release.sh"
ROLLBACK_SCRIPT="$SCRIPTS_DIR/rollback-release.sh"
RELEASES="$BASE/releases"
CURRENT="$BASE/current"
LOCK_FILE="$BASE/deploy.lock"

PUBLIC_DIRS=(
    "assets"
    "build"
    "excursions"
    "images"
    "private"
    "ressources"
)

error() {
    echo "ERROR: $*" >&2
    exit 1
}

cleanup() {
    if [[ -n "${TEMP_LINK:-}" && -L "$TEMP_LINK" ]]; then
        rm -f -- "$TEMP_LINK"
    fi

    # Remove incomplete public snapshots.
    if [[ "${PUBLIC_BACKUP_READY:-0}" -eq 0 &&
          -n "${PUBLIC_BACKUP_DIR:-}" &&
          -d "$PUBLIC_BACKUP_DIR" ]]; then
        rm -rf -- "$PUBLIC_BACKUP_DIR"
    fi
}

handle_deployment_failure() {
    local status="${1:-1}"
    local reason="${2:-Deployment failed}"
    local restore_failed=0

    trap - ERR
    set +e

    echo "ERROR: $reason" >&2

    # Restore public directories if publication started.
    if [[ "${PUBLIC_PUBLISHED:-0}" -eq 1 &&
          "${PUBLIC_BACKUP_READY:-0}" -eq 1 ]]; then

        echo "Restoring previous public directories..." >&2

        for dir in "${PUBLIC_DIRS[@]}"; do
            if ! rsync -a --delete \
                "$PUBLIC_BACKUP_DIR/$dir/" \
                "$WEBROOT/$dir/"; then

                echo "CRITICAL: Failed to restore public directory: $dir" >&2
                restore_failed=1
            fi
        done

        if [[ "$restore_failed" -eq 0 ]]; then
            echo "Previous public directories successfully restored." >&2
        fi
    fi

    # Restore the previous Laravel release if activation occurred.
    if [[ "${ACTIVATED:-0}" -eq 1 ]]; then

        echo "Attempting automatic application rollback..." >&2

        if ! DEPLOY_LOCK_HELD=1 ROLLBACK_AUTOMATIC=1 bash "$ROLLBACK_SCRIPT" "$PREVIOUS_RELEASE_ID"; then
            echo "CRITICAL: Automatic application rollback failed." >&2
            restore_failed=1
        fi
    fi

    # Database migrations are deliberately not rolled back automatically.
    if [[ "${MIGRATIONS_STARTED:-0}" -eq 1 ]]; then

        if [[ "${MIGRATIONS_COMPLETED:-0}" -eq 1 ]]; then
            echo "WARNING: Database migrations completed." >&2
            echo "Application rollback does not revert database migrations." >&2
        else
            echo "WARNING: Database migrations started but did not complete." >&2
        fi

        echo "A database inspection or manual restoration may be necessary." >&2
    fi

    if [[ "$restore_failed" -eq 1 ]]; then
        echo "CRITICAL: Manual intervention is required." >&2
    fi

    exit "$status"
}

handle_unexpected_error() {
    local status=$?
    local line="${BASH_LINENO[0]:-unknown}"

    handle_deployment_failure \
        "$status" \
        "Unexpected command failure at line $line."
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

PUBLIC_BACKUP_DIR="$BASE/backups/public-$RELEASE_ID"

TEMP_LINK=""
ACTIVATED=0
DEPLOYMENT_SUCCESS=0

PUBLIC_BACKUP_READY=0
PUBLIC_PUBLISHED=0

MIGRATIONS_STARTED=0
MIGRATIONS_COMPLETED=0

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

[[ -f "$BASE/shared/.env" ]] ||
    error "Shared environment file is missing."

[[ -d "$BASE/shared/storage" ]] ||
    error "Shared storage directory is missing."

[[ -L "$CURRENT" ]] ||
    error "Current release is not a symbolic link."

[[ -x "$PHP_BIN" ]] ||
    error "PHP executable not found."

[[ ! -e "$PUBLIC_BACKUP_DIR" ]] ||
    error "A public backup already exists for this release."

for dir in "${PUBLIC_DIRS[@]}"; do

    [[ -d "$STAGING_DIR/$dir" && ! -L "$STAGING_DIR/$dir" ]] ||
        error "Invalid staged public directory: $dir"

    [[ -d "$WEBROOT/$dir" && ! -L "$WEBROOT/$dir" ]] ||
        error "Invalid public webroot directory: $dir"

done

for script in "$BACKUP_SCRIPT" "$PREPARE_SCRIPT" "$ROLLBACK_SCRIPT"; do
    [[ -f "$script" ]] ||
        error "Required script is missing: $(basename "$script")"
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

trap cleanup EXIT
trap 'handle_unexpected_error' ERR

export DEPLOY_BASE="$BASE"
export WEBROOT
export PHP_BIN
export RELEASE_ID
export DB_HOST
export HEALTH_URL

echo "Starting production deployment..."
echo "Previous release: $PREVIOUS_RELEASE_ID"
echo "New release: $RELEASE_ID"


echo "Creating database backup..."

DB_PASSWORD_VALUE="$DB_PASSWORD"
unset DB_PASSWORD

AUTOLOAD="$CURRENT/vendor/autoload.php"

DB_PASSWORD="$DB_PASSWORD_VALUE" \
DB_HOST="$DB_HOST" \
DEPLOY_BASE="$BASE" \
PHP_BIN="$PHP_BIN" \
AUTOLOAD="$AUTOLOAD" \
    bash "$BACKUP_SCRIPT"

unset DB_PASSWORD_VALUE

echo "Database backup completed."


echo "Preparing new release..."

DEPLOY_LOCK_HELD=1 bash "$PREPARE_SCRIPT"

echo "Release preparation completed."


echo "Running database migrations..."

MIGRATIONS_STARTED=1

"$PHP_BIN" "$RELEASE_DIR/artisan" migrate --force --no-interaction

MIGRATIONS_COMPLETED=1

echo "Database migrations completed."


echo "Backing up existing public directories..."

mkdir -m 700 "$PUBLIC_BACKUP_DIR"

for dir in "${PUBLIC_DIRS[@]}"; do

    mkdir -p "$PUBLIC_BACKUP_DIR/$dir"

    rsync -a \
        "$WEBROOT/$dir/" \
        "$PUBLIC_BACKUP_DIR/$dir/"

done

PUBLIC_BACKUP_READY=1

echo "Public directory backup completed."


echo "Publishing public directories..."

# Set this before the first rsync so partial publication
# is also covered by the failure handler.
PUBLIC_PUBLISHED=1

for dir in "${PUBLIC_DIRS[@]}"; do

    rsync -a --delete \
        "$STAGING_DIR/$dir/" \
        "$WEBROOT/$dir/"

done

echo "Public directories published successfully."


echo "Activating new release..."

TEMP_LINK="$BASE/current.new.$$"
ln -s "releases/$RELEASE_ID" "$TEMP_LINK"
mv -Tf "$TEMP_LINK" "$CURRENT"
TEMP_LINK=""
ACTIVATED=1

if [[ "$(readlink "$CURRENT")" != "releases/$RELEASE_ID" ]]; then
    false
fi

echo "New release activated."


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

    handle_deployment_failure \
        1 \
        "New release failed the health check."

fi

DEPLOYMENT_SUCCESS=1

echo "Production deployment completed successfully."
echo "Active release: $RELEASE_ID"
echo "Previous release: $PREVIOUS_RELEASE_ID"
echo "Public backup retained for manual recovery."
