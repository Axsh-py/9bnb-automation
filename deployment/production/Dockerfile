FROM php:8.4-fpm-bookworm AS app
RUN apt-get update && apt-get install -y --no-install-recommends \
    git unzip libzip-dev libonig-dev libfcgi-bin \
    && docker-php-ext-install -j$(nproc) pdo_mysql bcmath pcntl zip mbstring opcache \
    && pecl install redis-6.3.0 && docker-php-ext-enable redis \
    && rm -rf /var/lib/apt/lists/*
COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer
WORKDIR /var/www/html
COPY laravel-microservice/composer.json laravel-microservice/composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --no-interaction --prefer-dist
COPY laravel-microservice/app app
COPY laravel-microservice/bootstrap bootstrap
COPY laravel-microservice/config config
COPY laravel-microservice/database/migrations database/migrations
COPY laravel-microservice/database/schema database/schema
COPY laravel-microservice/database/export database/export
COPY laravel-microservice/database/seeders database/seeders
COPY laravel-microservice/public public
COPY laravel-microservice/resources resources
COPY laravel-microservice/routes routes
COPY laravel-microservice/artisan ./
RUN mkdir -p storage/app/private storage/app/public storage/logs storage/framework/cache/data storage/framework/sessions storage/framework/views bootstrap/cache \
    && composer dump-autoload --no-dev --classmap-authoritative --no-interaction \
    && composer check-platform-reqs --no-dev \
    && chown -R www-data:www-data storage bootstrap/cache \
    && chmod -R u+rwX storage bootstrap/cache
COPY deployment/production/php.ini /usr/local/etc/php/conf.d/production.ini
COPY deployment/production/fpm.conf /usr/local/etc/php-fpm.d/zz-health.conf
COPY --chmod=755 deployment/production/app-entrypoint.sh /usr/local/bin/content-entrypoint
USER www-data
ENTRYPOINT ["content-entrypoint"]
CMD ["php-fpm", "-F"]

FROM mysql:8.0 AS database-tools
COPY laravel-microservice/database/schema /ops/schema
COPY --chmod=755 deployment/production/backup.sh /ops/backup.sh
COPY --chmod=755 deployment/production/restore-drill.sh /ops/restore-drill.sh
ENTRYPOINT ["sh", "/ops/backup.sh"]

FROM nginx:stable-alpine AS web
COPY --from=app /var/www/html/public /var/www/html/public
COPY deployment/production/nginx.conf /etc/nginx/conf.d/default.conf
