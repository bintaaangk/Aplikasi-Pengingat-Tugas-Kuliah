FROM php:8.2-apache

# Install dependensi dasar, PostgreSQL, dan SQLite
RUN apt-get update && apt-get install -y \
    libpq-dev \
    libsqlite3-dev \
    sqlite3 \
    zip \
    unzip \
    git \
    && docker-php-ext-install pdo pdo_pgsql pdo_sqlite

# Mengaktifkan mod_rewrite Apache agar routing API Laravel berfungsi
RUN a2enmod rewrite

# Mengarahkan root folder Apache langsung ke folder /public Laravel
ENV APACHE_DOCUMENT_ROOT /var/www/html/public
RUN sed -ri -e 's!/var/www/html!${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/sites-available/*.conf
RUN sed -ri -e 's!/var/www/!${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/apache2.conf /etc/apache2/conf-available/*.conf

# Memasukkan Composer ke dalam container
COPY --from=composer:latest /usr/bin/composer /usr/bin/composer
