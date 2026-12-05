#!/usr/bin/env bash
set -Eeuo pipefail

BASE="${DEPLOY_BASE:?DEPLOY_BASE is required}"
RELEASES="$BASE/releases"
CURRENT="$BASE/current"
LOCK_FILE="$BASE/deploy.lock"
HEALTH_URL="${HEALTH_URL:?HEALTH_URL is required}"
PHP_BIN="${PHP_BIN:-/usr/bin/php-8.5}"

TEMP_LINK=""
PREVIOUS_TARGET=""

cleanup() {
    if [[ -n "$TEMP_LINK" && -L "$TEMP_LINK" ]]; then
        rm -f "$TEMP_LINK"
    fi
}
trap cleanup EXIT

error() {
    echo "ERROR: $*" >&2
    exit 1
}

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
            printf "%s %-45s -> %s\n" "$marker" "$name" "$(readlink "$path")"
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

[[ -e "$TARGET" || -L "$TARGET" ]] ||
    error "Target release does not exist: $RELEASE_ID"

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

[[ -L "$CURRENT" ]] ||
    error "Current release is not a symbolic link."

[[ -x "$PHP_BIN" ]] ||
    error "PHP executable not found."

command -v flock >/dev/null 2>&1 ||
    error "flock is not available."

command -v curl >/dev/null 2>&1 ||
    error "curl is not available."

# Acquire the deployment lock unless the caller already owns it.
if [[ "${DEPLOY_LOCK_HELD:-0}" != "1" ]]; then
    exec 9>"$LOCK_FILE"

    if ! flock -n 9; then
        error "Another deployment or rollback is already running."
    fi
fi

PREVIOUS_TARGET="$(readlink "$CURRENT")"

if [[ "$(readlink -f "$CURRENT")" == "$(readlink -f "$TARGET")" ]]; then
    error "The requested release is already active."
fi

echo "Previous release: $PREVIOUS_TARGET"
echo "Target release: $RELEASE_ID"
echo "Checking target Laravel application..."

"$PHP_BIN" "$TARGET/artisan" about --only=environment >/dev/null ||
    error "Target Laravel application failed its CLI check."

# Create a temporary symbolic link and atomically replace current.
TEMP_LINK="$BASE/current.rollback.$$"
ln -s "releases/$RELEASE_ID" "$TEMP_LINK"
mv -Tf "$TEMP_LINK" "$CURRENT"
TEMP_LINK=""

echo "Target release activated."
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
    echo "Rollback completed successfully."
    echo "Active release: $RELEASE_ID"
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

if [[ "$(readlink "$CURRENT")" != "$PREVIOUS_TARGET" ]]; then
    error "CRITICAL: Previous release restoration could not be verified."
fi

echo "Previous release link restored. Checking application health..." >&2

RESTORE_OK=0

for attempt in 1 2 3; do
    if curl -4 -fsS --max-time 15 -o /dev/null "$HEALTH_URL"; then
        RESTORE_OK=1
        break
    fi

    echo "Restoration health check attempt $attempt failed." >&2
    sleep 2
done

if [[ "$RESTORE_OK" -eq 1 ]]; then
    echo "Previous release successfully restored and healthy: $PREVIOUS_TARGET" >&2
else
    echo "CRITICAL: Previous release was restored, but the health check still fails." >&2
    echo "Manual investigation is required." >&2
fi

echo "Please investigate the failed release." >&2
exit 1
