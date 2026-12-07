#!/bin/sh
# Daily MySQL backup for the content automation database.
#
# Required: MYSQL_HOST, MYSQL_DATABASE, MYSQL_USER (read-only backup account), MYSQL_PASSWORD.
# Optional:
#   BACKUP_RETENTION_DAYS        local retention, 2-365 (default 14)
#   BACKUP_ENCRYPTION_KEY_FILE   file holding a passphrase; when set, dumps are AES-256 encrypted
#   BACKUP_S3_URI                s3://bucket/prefix for off-host copies (needs the aws CLI and its
#                                credentials supplied by the operator; nothing is uploaded otherwise)
# Run with "once" for a single backup.
set -eu
umask 077
: "${MYSQL_HOST:?}" "${MYSQL_DATABASE:?}" "${MYSQL_USER:?}" "${MYSQL_PASSWORD:?}"
retention=${BACKUP_RETENTION_DAYS:-14}
case "$retention" in ''|*[!0-9]*) echo 'Invalid retention' >&2; exit 1;; esac
test "$retention" -ge 2 && test "$retention" -le 365
dir=${BACKUP_DIR:-/backups}
mkdir -p "$dir"
# The password reaches the client through an option file, never the process list.
defaults=$(mktemp)
printf '[client]\nhost=%s\nuser=%s\npassword=%s\n' "$MYSQL_HOST" "$MYSQL_USER" "$MYSQL_PASSWORD" >"$defaults"
partial=
# A failed or interrupted dump never leaves its own unverified file behind.
trap 'rm -f "$defaults"; if test -n "$partial"; then rm -f "$partial" "$partial.sql.gz"; fi' EXIT
trap 'exit 0' TERM INT

wait_for_database() {
    attempts=0
    until mysqladmin --defaults-extra-file="$defaults" ping --silent >/dev/null 2>&1; do
        attempts=$((attempts + 1))
        if test "$attempts" -ge 60; then echo 'Database is not accepting connections' >&2; return 1; fi
        sleep 5
    done
}

encrypt() {
    if test -n "${BACKUP_ENCRYPTION_KEY_FILE:-}"; then
        test -s "$BACKUP_ENCRYPTION_KEY_FILE" || { echo 'Encryption key file is empty or missing' >&2; return 1; }
        openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass "file:$BACKUP_ENCRYPTION_KEY_FILE" -in "$1" -out "$2"
        rm -f "$1"
    else
        mv "$1" "$2"
    fi
}

while :; do
    wait_for_database
    stamp=$(date -u +%Y%m%dT%H%M%SZ)
    suffix=sql.gz
    test -n "${BACKUP_ENCRYPTION_KEY_FILE:-}" && suffix=sql.gz.enc
    partial="$dir/content-$stamp.partial"
    complete="$dir/content-$stamp.$suffix"
    # Consistent InnoDB snapshot without locking writers; triggers and routines are part of the schema.
    mysqldump --defaults-extra-file="$defaults" --single-transaction --quick --routines --triggers --events \
        --set-gtid-purged=OFF --no-tablespaces --hex-blob --default-character-set=utf8mb4 "$MYSQL_DATABASE" \
        | gzip -9 >"$partial.sql.gz"
    # A complete dump ends with mysqldump's completion marker; a truncated archive fails gzip -t.
    gzip -t "$partial.sql.gz"
    gzip -dc "$partial.sql.gz" | tail -n 1 | grep -q '^-- Dump completed'
    encrypt "$partial.sql.gz" "$partial"
    mv "$partial" "$complete"
    partial=
    sha256sum "$complete" | sed "s|$dir/||" >"$complete.sha256"
    if test -n "${BACKUP_S3_URI:-}"; then
        command -v aws >/dev/null || { echo 'BACKUP_S3_URI is set but the aws CLI is missing' >&2; exit 1; }
        aws s3 cp --only-show-errors --sse AES256 "$complete" "$BACKUP_S3_URI/$(basename "$complete")"
        aws s3 cp --only-show-errors --sse AES256 "$complete.sha256" "$BACKUP_S3_URI/$(basename "$complete").sha256"
        date +%s >"$dir/last-offhost-success"
    fi
    date +%s >"$dir/last-success"
    # Only this script's completed dumps, inside the dedicated backup volume.
    find "$dir" -maxdepth 1 -type f -name 'content-*.sql.gz*' -mtime +"$retention" -delete
    # Partials older than a day cannot belong to a running dump (for example after SIGKILL).
    find "$dir" -maxdepth 1 -type f -name 'content-*.partial*' -mtime +1 -delete
    echo "Database backup completed: $stamp"
    if test "${1:-}" = once; then exit 0; fi
    sleep 86400 & wait $!
done
