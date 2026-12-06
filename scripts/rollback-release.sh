#!/usr/bin/env bash
set -Eeuo pipefail

BASE="${DEPLOY_BASE:?DEPLOY_BASE is required}"
WEBROOT="${WEBROOT:?WEBROOT is required}"
RELEASES="$BASE/releases"
CURRENT="$BASE/current"
LOCK_FILE="$BASE/deploy.lock"
HEALTH_URL="${HEALTH_URL:?HEALTH_URL is required}"
PHP_BIN="${PHP_BIN:-/usr/bin/php-8.5}"

ROLLBACK_AUTOMATIC="${ROLLBACK_AUTOMATIC:-0}"

PUBLIC_DIRS=(
    "assets"
    "build"
    "excursions"
    "images"
    "private"
    "ressources"
)

TEMP_LINK=""
PREVIOUS_TARGET=""
PUBLIC_SNAPSHOT=""
ACTIVATED=0

error() {
    echo "ERROR: $*" >&2
    exit 1
}

cleanup() {
    if [[ -n "$TEMP_LINK" && -L "$TEMP_LINK" ]]; then
        rm -f -- "$TEMP_LINK"
    fi
}

trap cleanup EXIT

show_releases() {
    echo "Available releases:"
    echo

    for path in "$RELEASES"/*; do
        [[ -e "$path" || -L "$path" ]] || continue

        name="$(basename "$path")"
        marker=" "

        if [[ -L "$CURRENT" ]] &&
           [[ "$(readlink -f "$CURRENT")" == "$(readlink -f "$path")" ]]; then
            marker="*"
        fi

        if [[ -L "$path" ]]; then
            printf "%s %-45s -> %s\n" \
                "$marker" "$name" "$(readlink "$path")"
        else
            printf "%s %s\n" "$marker" "$name"
        fi
    done

    echo
    echo "* Active release"
}

if [[ "${1:-}" == "--list" || "${1:-}" == "-l" ]]; then
    [[ $# -eq 1 ]] || error "Unexpected arguments."
    [[ -d "$RELEASES" ]] || error "Releases directory not found."
    show_releases
    exit 0
fi

[[ $# -eq 1 ]] || error "Usage: rollback-release.sh --list (-l) | RELEASE_ID"

RELEASE_ID="$1"

[[ "$RELEASE_ID" =~ ^[A-Za-z0-9._-]+$ ]] ||
    error "Invalid release identifier."

[[ "$RELEASE_ID" != "." && "$RELEASE_ID" != ".." ]] ||
    error "Invalid release identifier."

TARGET="$RELEASES/$RELEASE_ID"


command -v flock >/dev/null 2>&1 ||
    error "flock is not available."

command -v curl >/dev/null 2>&1 ||
    error "curl is not available."

command -v rsync >/dev/null 2>&1 ||
    error "rsync is not available."

[[ -x "$PHP_BIN" ]] ||
    error "PHP executable not found."


if [[ "${DEPLOY_LOCK_HELD:-0}" != "1" ]]; then

    exec 9>"$LOCK_FILE"

    if ! flock -n 9; then
        error "Another deployment or rollback is already running."
    fi

fi


[[ -L "$CURRENT" ]] ||
    error "Current release is not a symbolic link."

PREVIOUS_TARGET="$(readlink "$CURRENT")"

if [[ ! "$PREVIOUS_TARGET" =~ ^releases/([A-Za-z0-9._-]+)$ ]]; then
    error "Current symlink has an unexpected target."
fi

PREVIOUS_RELEASE_ID="${BASH_REMATCH[1]}"

[[ -e "$RELEASES/$PREVIOUS_RELEASE_ID" ]] ||
    error "Current release target does not exist."

[[ -e "$TARGET" || -L "$TARGET" ]] ||
    error "Target release does not exist."

[[ -f "$TARGET/artisan" ]] ||
    error "Target release does not contain artisan."

[[ -f "$TARGET/vendor/autoload.php" ]] ||
    error "Target release has no Composer autoloader."

[[ -f "$TARGET/.env" ]] ||
    error "Target release cannot access the shared environment file."

[[ -d "$TARGET/storage" ]] ||
    error "Target release cannot access shared storage."

[[ -d "$TARGET/bootstrap/cache" ]] ||
    error "Target release has no bootstrap/cache directory."

[[ "$RELEASE_ID" != "$PREVIOUS_RELEASE_ID" ]] ||
    error "The requested release is already active."


echo "Previous release: $PREVIOUS_RELEASE_ID"
echo "Target release: $RELEASE_ID"

echo "Checking target Laravel application..."

if ! "$PHP_BIN" "$TARGET/artisan" about --only=environment >/dev/null; then
    error "Target Laravel application failed its CLI check."
fi


if [[ "$ROLLBACK_AUTOMATIC" == "1" ]]; then

    echo "Automatic rollback mode enabled."

    echo "Activating previous release..."
    TEMP_LINK="$BASE/current.rollback.$$"
    ln -s "releases/$RELEASE_ID" "$TEMP_LINK"
    mv -Tf "$TEMP_LINK" "$CURRENT"

    TEMP_LINK=""
    ACTIVATED=1

    if [[ "$(readlink "$CURRENT")" != "releases/$RELEASE_ID" ]]; then
        error "Automatic rollback activation could not be verified."
    fi

    echo "Previous release activated."
    echo "Checking application health..."

    for attempt in 1 2 3; do

        if curl -4 -fsS --max-time 15 -o /dev/null "$HEALTH_URL"; then
            echo "Automatic rollback completed successfully."
            echo "Active release: $RELEASE_ID"
            exit 0
        fi

        echo "Health check attempt $attempt failed."
        sleep 2

    done

    echo "CRITICAL: Previous release was activated but is not healthy." >&2
    echo "It remains active. The failed release will not be reactivated." >&2
    echo "Manual investigation is required." >&2

    exit 1
fi


echo "Manual rollback mode enabled."

PUBLIC_SOURCE_BACKUP="$BASE/backups/public-$PREVIOUS_RELEASE_ID"

[[ -d "$PUBLIC_SOURCE_BACKUP" ]] ||
    error "Public backup for the target release is unavailable."

# Validate all source and destination directories.
for dir in "${PUBLIC_DIRS[@]}"; do

    [[ -d "$PUBLIC_SOURCE_BACKUP/$dir" &&
       ! -L "$PUBLIC_SOURCE_BACKUP/$dir" ]] ||
        error "Public backup is incomplete: $dir"

    [[ -d "$WEBROOT/$dir" &&
       ! -L "$WEBROOT/$dir" ]] ||
        error "Public webroot directory is invalid: $dir"

done


PUBLIC_SNAPSHOT="$BASE/backups/manual-public-$PREVIOUS_RELEASE_ID-$(date -u +%Y%m%d-%H%M%S)-$$"

echo "Backing up current public directories..."

mkdir -m 700 "$PUBLIC_SNAPSHOT"

for dir in "${PUBLIC_DIRS[@]}"; do

    mkdir -p "$PUBLIC_SNAPSHOT/$dir"

    if ! rsync -a \
        "$WEBROOT/$dir/" \
        "$PUBLIC_SNAPSHOT/$dir/"; then

        error "Could not back up current public directory: $dir"
    fi

done

echo "Current public directories backed up."


echo "Restoring target public directories..."

for dir in "${PUBLIC_DIRS[@]}"; do

    if ! rsync -a --delete \
        "$PUBLIC_SOURCE_BACKUP/$dir/" \
        "$WEBROOT/$dir/"; then

        echo "ERROR: Failed to restore public directory: $dir" >&2
        echo "Restoring previous public directories..." >&2

        RESTORE_FAILED=0

        for restore_dir in "${PUBLIC_DIRS[@]}"; do

            if ! rsync -a --delete \
                "$PUBLIC_SNAPSHOT/$restore_dir/" \
                "$WEBROOT/$restore_dir/"; then

                RESTORE_FAILED=1
            fi

        done

        if [[ "$RESTORE_FAILED" -eq 1 ]]; then
            echo "CRITICAL: Public directory restoration failed." >&2
            echo "Manual intervention is required." >&2
        fi

        exit 1
    fi

done


echo "Activating target release..."

# Create a temporary symbolic link and atomically replace current.
TEMP_LINK="$BASE/current.rollback.$$"

if ! ln -s "releases/$RELEASE_ID" "$TEMP_LINK"; then
    echo "ERROR: Could not create the activation link." >&2

    RESTORE_FAILED=0

    for dir in "${PUBLIC_DIRS[@]}"; do
        if ! rsync -a --delete \
            "$PUBLIC_SNAPSHOT/$dir/" \
            "$WEBROOT/$dir/"; then
            RESTORE_FAILED=1
            echo "CRITICAL: Could not restore public directory: $dir" >&2
        fi
    done

    [[ "$RESTORE_FAILED" -eq 0 ]] ||
        error "Public restoration failed. Manual intervention is required."

    error "Target release was not activated; previous public files restored."
fi

if ! mv -Tf "$TEMP_LINK" "$CURRENT"; then
    echo "ERROR: Could not activate target release." >&2

    RESTORE_FAILED=0

    for dir in "${PUBLIC_DIRS[@]}"; do
        if ! rsync -a --delete \
            "$PUBLIC_SNAPSHOT/$dir/" \
            "$WEBROOT/$dir/"; then
            RESTORE_FAILED=1
            echo "CRITICAL: Could not restore public directory: $dir" >&2
        fi
    done

    [[ "$RESTORE_FAILED" -eq 0 ]] ||
        error "Public restoration failed. Manual intervention is required."

    error "Previous application release remains active; public files restored."
fi

TEMP_LINK=""
ACTIVATED=1

if [[ "$(readlink "$CURRENT")" != "releases/$RELEASE_ID" ]]; then
    error "Target release activation could not be verified."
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

if [[ "$HEALTH_OK" -eq 1 ]]; then

    echo "Manual rollback completed successfully."
    echo "Active release: $RELEASE_ID"
    echo "Previous public files snapshot retained."

    exit 0
fi

echo "ERROR: Target release failed the health check." >&2
echo "Restoring previous release..." >&2

TEMP_LINK="$BASE/current.restore.$$"

if ! ln -s "$PREVIOUS_TARGET" "$TEMP_LINK"; then
    error "CRITICAL: Could not create the restoration link."
fi

if ! mv -Tf "$TEMP_LINK" "$CURRENT"; then
    error "CRITICAL: Could not restore the previous release."
fi

TEMP_LINK=""
ACTIVATED=0

echo "Restoring previous public directories..." >&2

RESTORE_FAILED=0

for dir in "${PUBLIC_DIRS[@]}"; do

    if ! rsync -a --delete \
        "$PUBLIC_SNAPSHOT/$dir/" \
        "$WEBROOT/$dir/"; then

        RESTORE_FAILED=1
        echo "CRITICAL: Could not restore public directory: $dir" >&2
    fi

done

if [[ "$RESTORE_FAILED" -eq 1 ]]; then
    error "Previous application restored, but public restoration failed."
fi

echo "Previous application and public files restored." >&2
echo "Checking restored application health..." >&2

for attempt in 1 2 3; do
    if curl -4 -fsS --max-time 15 -o /dev/null "$HEALTH_URL"; then
        echo "Previous application successfully restored and healthy." >&2
        exit 1
    fi

    echo "Restoration health check attempt $attempt failed." >&2
    sleep 2
done

echo "CRITICAL: Previous application was restored but remains unhealthy." >&2
echo "Manual investigation is required." >&2

exit 1
