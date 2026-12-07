#!/bin/sh
set -eu
umask 077
: "${MYSQL_HOST:?}" "${MYSQL_DATABASE:?}" "${MYSQL_USER:?}" "${MYSQL_PWD:?}" "${RELEASE_TAG:?}"
run_mysql() { mysql --host="$MYSQL_HOST" --user="$MYSQL_USER" "$@"; }
dump_mysql() { mysqldump --host="$MYSQL_HOST" --user="$MYSQL_USER" "$@"; }
case "$MYSQL_DATABASE" in ''|*[!a-zA-Z0-9_]*) echo 'Invalid database name' >&2; exit 1;; esac
retention=${BACKUP_RETENTION_DAYS:-14}
case "$retention" in ''|*[!0-9]*) echo 'Invalid retention' >&2; exit 1;; esac
test "$retention" -ge 2 && test "$retention" -le 365
mkdir -p /backups
partial=
workspace=
dump_pid=
cleanup() {
    if test -n "$dump_pid"; then kill "$dump_pid" 2>/dev/null || true; fi
    if test -n "$partial"; then rm -f -- "$partial"; fi
    case "$workspace" in /backups/.content-*.partial) rm -rf -- "$workspace";; esac
}
trap cleanup EXIT
trap 'exit 0' TERM INT
wait_for_database() {
    attempts=0
    until run_mysql --connect-timeout=5 --database="$MYSQL_DATABASE" --execute='SELECT 1' >/dev/null 2>&1; do
        attempts=$((attempts + 1))
        if test "$attempts" -ge 60; then echo 'Database is not accepting connections' >&2; return 1; fi
        sleep 5
    done
}
while :; do
    wait_for_database
    stamp=$(date -u +%Y%m%dT%H%M%SZ)
    workspace="/backups/.content-$stamp.partial"
    partial="/backups/content-$stamp.tar.gz.partial"
    complete="/backups/content-$stamp.tar.gz"
    test ! -e "$workspace" && test ! -e "$partial" && test ! -e "$complete"
    mkdir "$workspace"
    cp -R /ops/schema "$workspace/schema"
    printf '%s\n' "$RELEASE_TAG" >"$workspace/release.txt"
    # No TRIGGER, DDL, PROCESS, or administrator privilege is granted to this account.
    # Guard definitions come from the exact immutable release bundled with the data.
    dump_mysql --single-transaction --quick --no-tablespaces --set-gtid-purged=OFF \
        --column-statistics=0 --skip-triggers --skip-routines --skip-events --skip-add-locks \
        --skip-comments --skip-dump-date --hex-blob --default-character-set=utf8mb4 \
        --ignore-table="$MYSQL_DATABASE.finalized_destination_evidence_claims" \
        --ignore-table="$MYSQL_DATABASE.finalized_destination_source_evidence" \
        "$MYSQL_DATABASE" >"$workspace/data.sql" &
    dump_pid=$!
    wait "$dump_pid"
    dump_pid=
    test -s "$workspace/data.sql"
    (cd "$workspace" && sha256sum data.sql release.txt schema/*.sql schema/*.json >SHA256SUMS)
    tar -C "$workspace" -czf "$partial" data.sql release.txt schema SHA256SUMS
    gzip -t "$partial"
    mv "$partial" "$complete"
    partial=
    rm -rf -- "$workspace"
    workspace=
    date +%s >/backups/last-success
    # Only this script's completed dumps, inside this dedicated container volume.
    find /backups -maxdepth 1 -type f -name 'content-*.tar.gz' -mtime +"$retention" -delete
    # Partials older than two days cannot belong to a running dump (for example after SIGKILL).
    find /backups -maxdepth 1 -type f -name 'content-*.tar.gz.partial' -mtime +1 -delete
    find /backups -maxdepth 1 -type d -name '.content-*.partial' -mtime +1 -exec rm -rf -- {} +
    echo "Database backup completed: $stamp"
    if test "${1:-}" = once; then exit 0; fi
    sleep 86400 & wait $!
done
