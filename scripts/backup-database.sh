#!/usr/bin/env bash
set -Eeuo pipefail

# Configuration
: "${DEPLOY_BASE:?DEPLOY_BASE is required}"
: "${DB_HOST:?DB_HOST is required}"
: "${DB_PASSWORD:?DB_PASSWORD is required}"

PHP_BIN="${PHP_BIN:-/usr/bin/php-8.5}"
ENV_FILE="$DEPLOY_BASE/shared/.env"
AUTOLOAD="${AUTOLOAD:-$DEPLOY_BASE/current/vendor/autoload.php}"
BACKUP_DIR="$DEPLOY_BASE/backups"
RETENTION=4

# Initial checks
for file in "$ENV_FILE" "$AUTOLOAD"; do
    if [[ ! -f "$file" ]]; then
        echo "ERROR: File not found: $file" >&2
        exit 1
    fi
done

if [[ ! -x "$PHP_BIN" ]]; then
    echo "ERROR: PHP executable not found: $PHP_BIN" >&2
    exit 1
fi

mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"
umask 077

# Read database credentials using Laravel's dotenv parser
DB_VALUES_RAW="$(
    "$PHP_BIN" -r '
        require $argv[1];
        $env = Dotenv\Dotenv::parse(file_get_contents($argv[2]));
        foreach (["DB_DATABASE", "DB_USERNAME"] as $key) {
            if (empty($env[$key])) {
                fwrite(STDERR, "Missing environment variable: $key\n");
                exit(1);
            }
            echo base64_encode($env[$key]), PHP_EOL;
        }
    ' "$AUTOLOAD" "$ENV_FILE"
)"

mapfile -t DB_VALUES <<< "$DB_VALUES_RAW"

if [[ "${#DB_VALUES[@]}" -ne 2 ]]; then
    echo "ERROR: Invalid database configuration." >&2
    exit 1
fi

DB_DATABASE="$(printf '%s' "${DB_VALUES[0]}" | base64 -d)"
DB_USERNAME="$(printf '%s' "${DB_VALUES[1]}" | base64 -d)"

# Create a temporary file inside the private backup directory
TEMP_FILE="$(mktemp "$BACKUP_DIR/.db-backup-XXXXXX")"
FINAL_FILE="$BACKUP_DIR/db-$(date -u +%Y%m%d-%H%M%S).sql.gz"

cleanup() {
    rm -f -- "$TEMP_FILE"
}
trap cleanup EXIT

# Pass the password through the environment, never as a command-line argument
export MYSQL_PWD="$DB_PASSWORD"
unset DB_PASSWORD

echo "Starting database backup..."

mysqldump \
    --host="$DB_HOST" \
    --user="$DB_USERNAME" \
    --single-transaction \
    --quick \
    --default-character-set=utf8mb4 \
    --no-tablespaces \
    "$DB_DATABASE" | gzip -c > "$TEMP_FILE"

unset MYSQL_PWD

# Validate the backup before publishing it
if [[ ! -s "$TEMP_FILE" ]]; then
    echo "ERROR: Backup file is empty." >&2
    exit 1
fi

gzip -t "$TEMP_FILE"

# Atomically publish the validated backup
mv -- "$TEMP_FILE" "$FINAL_FILE"
trap - EXIT

chmod 600 "$FINAL_FILE"

echo "Backup successfully validated: $(basename "$FINAL_FILE")"

# Retain only the most recent backups
mapfile -t OLD_BACKUPS < <(
    find "$BACKUP_DIR" -maxdepth 1 -type f -name 'db-*.sql.gz' \
        -printf '%T@ %p\n' |
        sort -nr |
        awk -v keep="$RETENTION" 'NR > keep { $1=""; sub(/^ /, ""); print }'
)

for old_backup in "${OLD_BACKUPS[@]}"; do
    rm -f -- "$old_backup"
done

echo "Backup rotation completed. Maximum retained backups: $RETENTION."
