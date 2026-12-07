#!/bin/sh
set -eu
umask 027
: "${APP_KEY:?Set APP_KEY outside the image}"
: "${DB_PASSWORD:?Set DB_PASSWORD outside the image}"
: "${REDIS_PASSWORD:?Set REDIS_PASSWORD outside the image}"
test "${APP_ENV:-}" = production
test "${APP_DEBUG:-false}" = false
mkdir -p storage/app/private storage/app/public storage/logs storage/framework/cache/data storage/framework/sessions storage/framework/views
# Runtime cache stays in each container, never in the image or shared between replicas.
php artisan config:cache --no-interaction
exec "$@"
