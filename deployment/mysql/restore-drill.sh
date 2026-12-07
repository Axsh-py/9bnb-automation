#!/bin/sh
# Restores a completed backup into a NEW drill database and reports row counts.
# It refuses to touch any existing database and never connects the application to the result.
#
# Required: MYSQL_HOST, MYSQL_DATABASE (the live database name, used only to refuse it),
#           MYSQL_USER / MYSQL_PASSWORD (an account allowed to CREATE a 9bnb_restore_* database),
#           RESTORE_DATABASE (9bnb_restore_*), RESTORE_FILE (content-*.sql.gz[.enc] in the backup volume).
# Optional: BACKUP_ENCRYPTION_KEY_FILE for encrypted backups.
set -eu
umask 077
: "${MYSQL_HOST:?}" "${MYSQL_DATABASE:?}" "${MYSQL_USER:?}" "${MYSQL_PASSWORD:?}"
: "${RESTORE_DATABASE:?Choose a NEW database prefixed 9bnb_restore_}"
: "${RESTORE_FILE:?Choose a completed backup file from the dedicated backup volume}"
dir=${BACKUP_DIR:-/backups}
case "$RESTORE_DATABASE" in 9bnb_restore_*) ;; *) echo 'Unsafe restore database name' >&2; exit 1;; esac
case "$RESTORE_DATABASE" in *[!a-zA-Z0-9_]*) echo 'Invalid database name' >&2; exit 1;; esac
case "$RESTORE_FILE" in content-*.sql.gz|content-*.sql.gz.enc) ;; *) echo 'Invalid backup name' >&2; exit 1;; esac
case "$RESTORE_FILE" in */*|*..*) echo 'Invalid backup path' >&2; exit 1;; esac
test "$RESTORE_DATABASE" != "$MYSQL_DATABASE"
test -s "$dir/$RESTORE_FILE"
if test -s "$dir/$RESTORE_FILE.sha256"; then (cd "$dir" && sha256sum -c "$RESTORE_FILE.sha256" >/dev/null); fi
defaults=$(mktemp)
trap 'rm -f "$defaults"' EXIT
printf '[client]\nhost=%s\nuser=%s\npassword=%s\n' "$MYSQL_HOST" "$MYSQL_USER" "$MYSQL_PASSWORD" >"$defaults"
exists=$(mysql --defaults-extra-file="$defaults" -N -e "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='$RESTORE_DATABASE'")
test "$exists" = 0 || { echo 'The drill database already exists; choose a new name. Nothing was overwritten.' >&2; exit 1; }

plain() {
    case "$RESTORE_FILE" in
        *.enc) test -s "${BACKUP_ENCRYPTION_KEY_FILE:-}" || { echo 'BACKUP_ENCRYPTION_KEY_FILE is required' >&2; exit 1; }
               openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass "file:$BACKUP_ENCRYPTION_KEY_FILE" -in "$dir/$RESTORE_FILE" | gzip -dc ;;
        *) gzip -dc "$dir/$RESTORE_FILE" ;;
    esac
}

mysql --defaults-extra-file="$defaults" -e "CREATE DATABASE \`$RESTORE_DATABASE\` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci"
plain | mysql --defaults-extra-file="$defaults" --default-character-set=utf8mb4 "$RESTORE_DATABASE"
mysql --defaults-extra-file="$defaults" -t -e "SELECT table_name, table_rows FROM information_schema.tables WHERE table_schema='$RESTORE_DATABASE' ORDER BY table_name"
echo "Restore completed in the separate drill database $RESTORE_DATABASE. No application is connected to it."
