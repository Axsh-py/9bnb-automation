#!/bin/sh
set -eu
# Runs only when initializing a NEW MySQL volume. No credentials are compiled into an image.
: "${MYSQL_DATABASE:?}" "${MYSQL_ROOT_PASSWORD:?}" "${DB_APP_USER:?}" "${DB_APP_PASSWORD:?}"
: "${DB_MIGRATOR_PASSWORD:?}" "${DB_BACKUP_PASSWORD:?}"
for identifier in "$MYSQL_DATABASE" "$DB_APP_USER"; do
    case "$identifier" in ''|*[!a-zA-Z0-9_]*) echo 'Invalid database/user identifier' >&2; exit 1;; esac
done
test "$DB_APP_USER" != root && test "$DB_APP_USER" != 9bnb_migrator && test "$DB_APP_USER" != 9bnb_backup
quote_password() { printf '%s' "$1" | sed "s/'/''/g"; }
app_password=$(quote_password "$DB_APP_PASSWORD")
migration_password=$(quote_password "$DB_MIGRATOR_PASSWORD")
backup_password=$(quote_password "$DB_BACKUP_PASSWORD")
MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --protocol=socket -uroot <<SQL
SET SESSION sql_mode='NO_BACKSLASH_ESCAPES';
CREATE USER '$DB_APP_USER'@'%' IDENTIFIED BY '$app_password';
CREATE USER '9bnb_migrator'@'%' IDENTIFIED BY '$migration_password';
CREATE USER '9bnb_backup'@'%' IDENTIFIED BY '$backup_password';
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON \`$MYSQL_DATABASE\`.* TO '$DB_APP_USER'@'%';
GRANT ALL PRIVILEGES ON \`$MYSQL_DATABASE\`.* TO '9bnb_migrator'@'%';
GRANT SELECT, SHOW VIEW ON \`$MYSQL_DATABASE\`.* TO '9bnb_backup'@'%';
SQL
