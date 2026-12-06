#!/usr/bin/env bash
set -Eeuo pipefail

# Required configuration
: "${DEPLOY_BASE:?DEPLOY_BASE is required}"
: "${WEBROOT:?WEBROOT is required}"
: "${RELEASE_ID:?RELEASE_ID is required}"

PHP_BIN="${PHP_BIN:-/usr/bin/php-8.5}"

RELEASES_DIR="$DEPLOY_BASE/releases"
RELEASE_DIR="$RELEASES_DIR/$RELEASE_ID"
SHARED_DIR="$DEPLOY_BASE/shared"
LOCK_FILE="$DEPLOY_BASE/deploy.lock"

# Validate release identifier
if [[ ! "$RELEASE_ID" =~ ^[A-Za-z0-9._-]+$ ]]; then
    echo "ERROR: Invalid release identifier." >&2
    exit 1
fi

# Check required tools and directories
for command_name in flock composer; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "ERROR: Required command is unavailable: $command_name" >&2
        exit 1
    fi
done

if [[ ! -x "$PHP_BIN" ]]; then
    echo "ERROR: PHP executable is unavailable." >&2
    exit 1
fi

if [[ ! -d "$RELEASE_DIR" || -L "$RELEASE_DIR" ]]; then
    echo "ERROR: Release directory is missing or invalid." >&2
    exit 1
fi

if [[ ! -f "$RELEASE_DIR/artisan" ||
      ! -f "$RELEASE_DIR/composer.json" ||
      ! -f "$RELEASE_DIR/composer.lock" ]]; then
    echo "ERROR: Release is missing required Laravel files." >&2
    exit 1
fi

if [[ ! -f "$SHARED_DIR/.env" ||
      ! -d "$SHARED_DIR/storage" ]]; then
    echo "ERROR: Shared application files are unavailable." >&2
    exit 1
fi

# Acquire deployment lock unless already held by the deployment orchestrator.
if [[ "${DEPLOY_LOCK_HELD:-0}" != "1" ]]; then
    exec 9>"$LOCK_FILE"

    if ! flock -n 9; then
        echo "ERROR: Another deployment is already running." >&2
        exit 1
    fi
fi

# Create or validate a symbolic link
ensure_link() {
    local target="$1"
    local link="$2"

    if [[ -L "$link" ]]; then
        if [[ "$(readlink "$link")" != "$target" ]]; then
            echo "ERROR: An unexpected symbolic link already exists." >&2
            exit 1
        fi
    elif [[ -e "$link" ]]; then
        echo "ERROR: A non-symlink file already exists where a link is required." >&2
        exit 1
    else
        ln -s "$target" "$link"
    fi
}

echo "Preparing release: $RELEASE_ID"

# Configure shared resources
ensure_link "$SHARED_DIR/.env" "$RELEASE_DIR/.env"
ensure_link "$SHARED_DIR/storage" "$RELEASE_DIR/storage"
ensure_link "$WEBROOT" "$RELEASE_DIR/public"

# Create release-local Laravel cache directory
mkdir -p "$RELEASE_DIR/bootstrap/cache"

if [[ ! -w "$RELEASE_DIR/bootstrap/cache" ||
      ! -w "$SHARED_DIR/storage/framework" ||
      ! -w "$SHARED_DIR/storage/logs" ]]; then
    echo "ERROR: Required application directories are not writable." >&2
    exit 1
fi

# Install production dependencies
COMPOSER_BIN="$(command -v composer)"

echo "Installing production dependencies..."

(
    cd "$RELEASE_DIR"

    "$PHP_BIN" "$COMPOSER_BIN" install \
        --no-dev \
        --prefer-dist \
        --optimize-autoloader \
        --no-interaction \
        --no-progress

    echo "Checking PHP platform requirements..."
    "$PHP_BIN" "$COMPOSER_BIN" check-platform-reqs --no-dev

    echo "Checking Laravel application..."
    "$PHP_BIN" artisan about --only=environment >/dev/null

    echo "Clearing and caching Laravel configuration..."
    "$PHP_BIN" artisan config:clear
    "$PHP_BIN" artisan config:cache

    echo "Clearing and caching Laravel routes..."
    "$PHP_BIN" artisan route:clear
    "$PHP_BIN" artisan route:cache

    echo "Clearing and caching Laravel views..."
    "$PHP_BIN" artisan view:clear
    "$PHP_BIN" artisan view:cache
)

echo "Release preparation completed successfully."
echo "The active release has not been changed."
