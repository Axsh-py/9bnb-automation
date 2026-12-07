#!/bin/sh
set -eu
: "${RESTORE_DATABASE:?Choose a NEW database prefixed 9bnb_restore_}"
: "${RESTORE_FILE:?Choose a completed backup file from the dedicated backup volume}"
: "${MYSQL_HOST:?}" "${MYSQL_DATABASE:?}" "${MYSQL_USER:?}" "${MYSQL_PWD:?}"
run_mysql() { mysql --host="$MYSQL_HOST" --user="$MYSQL_USER" "$@"; }
dump_mysql() { mysqldump --host="$MYSQL_HOST" --user="$MYSQL_USER" "$@"; }
case "$RESTORE_DATABASE" in 9bnb_restore_*) ;; *) echo 'Unsafe restore database name' >&2; exit 1;; esac
case "$RESTORE_DATABASE" in *[!a-zA-Z0-9_]*) echo 'Invalid database name' >&2; exit 1;; esac
case "$RESTORE_FILE" in content-*.tar.gz) ;; *) echo 'Invalid backup name' >&2; exit 1;; esac
case "$RESTORE_FILE" in */*|*..*) echo 'Invalid backup path' >&2; exit 1;; esac
test "$RESTORE_DATABASE" != "$MYSQL_DATABASE"
test -s "/backups/$RESTORE_FILE"
workspace=$(mktemp -d /tmp/9bnb-restore.XXXXXXXX)
trap 'case "$workspace" in /tmp/9bnb-restore.*) rm -rf -- "$workspace";; esac' EXIT
trap 'exit 1' TERM INT
# Reject paths or special files outside the known release bundle before extraction.
tar -tzf "/backups/$RESTORE_FILE" >"$workspace/members"
while IFS= read -r member; do
    case "$member" in data.sql|release.txt|SHA256SUMS|schema/|schema/mysql-*.sql|schema/mysql-*.json) ;; *) echo 'Unexpected archive member' >&2; exit 1;; esac
    case "$member" in *..*|/*) echo 'Unsafe archive member' >&2; exit 1;; esac
done <"$workspace/members"
if tar -tvzf "/backups/$RESTORE_FILE" | grep -E '^[^d-]' >/dev/null; then echo 'Special archive members are forbidden' >&2; exit 1; fi
tar --no-same-owner --no-same-permissions -xzf "/backups/$RESTORE_FILE" -C "$workspace"
(cd "$workspace" && sha256sum --check --strict SHA256SUMS >/dev/null)
# CREATE fails if the name exists; no overwrite/drop/clean option is used.
run_mysql --execute="CREATE DATABASE \`$RESTORE_DATABASE\` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin"
run_mysql "$RESTORE_DATABASE" <"$workspace/data.sql"
for component in primitives transaction-functions expression-functions type-normalizers immediate-triggers deferred-procedures deferred-triggers row-checks views; do
    run_mysql --init-command="SET SESSION sql_mode='ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION,NO_BACKSLASH_ESCAPES'" \
        "$RESTORE_DATABASE" <"$workspace/schema/mysql-$component.sql"
done
violations=$(run_mysql --batch --skip-column-names "$RESTORE_DATABASE" <"$workspace/schema/mysql-verify-data.sql")
if test -n "$violations"; then echo 'Restored data violated a row or foreign-key contract' >&2; exit 1; fi
dump_mysql --single-transaction --quick --no-tablespaces --set-gtid-purged=OFF \
    --column-statistics=0 --skip-triggers --skip-routines --skip-events --skip-add-locks \
    --skip-comments --skip-dump-date --hex-blob --default-character-set=utf8mb4 \
    --ignore-table="$RESTORE_DATABASE.finalized_destination_evidence_claims" \
    --ignore-table="$RESTORE_DATABASE.finalized_destination_source_evidence" \
    "$RESTORE_DATABASE" >"$workspace/restored.sql"
# MySQL adds an explicit, redundant CHARACTER SET when re-creating a column with
# this collation. Normalize only column DDL, never INSERT lines or stored values.
sed '/^  `/s/ CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin/ COLLATE utf8mb4_0900_bin/g' "$workspace/data.sql" >"$workspace/original-canonical.sql"
sed '/^  `/s/ CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin/ COLLATE utf8mb4_0900_bin/g' "$workspace/restored.sql" >"$workspace/restored-canonical.sql"
original_digest=$(sha256sum "$workspace/original-canonical.sql" | cut -d ' ' -f 1)
restored_digest=$(sha256sum "$workspace/restored-canonical.sql" | cut -d ' ' -f 1)
if test "$original_digest" != "$restored_digest"; then echo 'Restored data dump checksum differs' >&2; exit 1; fi
echo 'Restore verified: canonical SQL dump SHA-256 matches, constraints pass, and release guards are installed. Target remains isolated.'
