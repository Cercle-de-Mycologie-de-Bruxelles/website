#!/usr/bin/env bash
set -Eeuo pipefail

# Validate required deployment base directory.
: "${DEPLOY_BASE:?DEPLOY_BASE is required}"

STAGING_DIR="$DEPLOY_BASE/staging"
BACKUPS_DIR="$DEPLOY_BASE/backups"
LOCK_FILE="$DEPLOY_BASE/deploy.lock"
KEEP=5

error() {
    echo "ERROR: $*" >&2
    exit 1
}

# Ensure required tools are available.
for cmd in flock find sort awk rm; do
    command -v "$cmd" >/dev/null 2>&1 || error "Required command is unavailable: $cmd"
done

# Acquire lock unless already held by a parent script.
if [[ "${DEPLOY_LOCK_HELD:-0}" != "1" ]]; then
    exec 9>"$LOCK_FILE"
    if ! flock -n 9; then
        error "Another deployment, rollback, or cleanup is already running."
    fi
fi

prune_entries() {
    local target_dir="$1"
    local pattern="$2"
    local keep="$3"

    if [[ ! -d "$target_dir" ]]; then
        echo "Directory does not exist, skipping: $target_dir"
        return 0
    fi

    # Collect entries sorted from newest to oldest by modification time.
    local -a entries=()
    mapfile -t entries < <(
        find "$target_dir" -maxdepth 1 -mindepth 1 \( -type d -o -type l \) -name "$pattern" \
            -printf '%T@ %p\n' |
            sort -nr |
            awk -v keep="$keep" 'NR > keep { $1=""; sub(/^ /, ""); print }'
    )

    if [[ "${#entries[@]}" -eq 0 ]]; then
        echo "No old entries to remove in $target_dir (keeping up to $keep)."
        return 0
    fi

    local entry
    for entry in "${entries[@]}"; do
        # Guard against empty or unexpected paths before deletion.
        if [[ -z "$entry" || "$entry" == "$target_dir" || "$entry" == "/" ]]; then
            error "Refusing to remove invalid path: $entry"
        fi

        echo "Removing old entry: $entry"
        rm -rf -- "$entry"
    done
}

echo "Starting cleanup (retaining the $KEEP most recent entries per target)..."

# Prune staged releases.
prune_entries "$STAGING_DIR" "*" "$KEEP"

# Prune public directory snapshots (excluding database dumps db-*.sql.gz).
prune_entries "$BACKUPS_DIR" "public-*" "$KEEP"
prune_entries "$BACKUPS_DIR" "manual-public-*" "$KEEP"

echo "Cleanup completed."