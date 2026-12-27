FROM php:8-apache

# Make a build step fail when any command in a pipe fails, instead of only the last one
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

#
# Give www-data the UID and GID of the default Linux / WSL user (1000). This way the web server, the container's shell
# and the host user all own the same files.
#
RUN groupmod -g 1000 www-data && \
    usermod -u 1000 -d /home/www-data -s /bin/bash www-data && \
    install -d -o www-data -g www-data /home/www-data && \
    find / -xdev \( -user 33 -o -group 33 \) -exec chown -h www-data:www-data {} +

# Install the packages we need to persist
RUN apt-get update && \
    apt-get install -y \
      ca-certificates \
      curl \
      git \
      mariadb-client \
      nano \
      openssl \
      sudo \
      supervisor \
      unzip \
      wget \
      xz-utils \
      zip && \
    rm -rf /var/lib/apt/lists/*

RUN mkdir -p /var/log/apache2 \
             /var/log/php \
             /var/log/supervisor \
             /var/www/dummy

#
# Install PIE, the successor of PECL, which PHP images no longer contain as of PHP 8.6
#
RUN curl -fsSL -o /usr/local/bin/pie https://github.com/php/pie/releases/latest/download/pie.phar && \
    chmod +x /usr/local/bin/pie && \
    pie --version

#
# Install PHP extensions
#
# The development packages are only needed to compile the extensions. They are removed in the same step, because removing
# them in a later step wouldn't make the image smaller. The libraries that the extensions use are kept.
#
# - imagick: the latest release (3.8.1) uses XtOffsetOf, which PHP 8.6 replaced by offsetof. The CFLAGS can be removed when
#   a newer version is released.
# - xdebug: use the alpha version when there is no stable version for this PHP version yet
#
RUN set -eux; \
    buildDeps=" \
      libbz2-dev \
      libfreetype-dev \
      libicu-dev \
      libjpeg-dev \
      libmagickwand-dev \
      libonig-dev \
      libpng-dev \
      libtool \
      libwebp-dev \
      libxml2-dev \
      libxslt1-dev \
      libzip-dev \
      zlib1g-dev \
    "; \
    apt-get update; \
    apt-get install -y $buildDeps; \
    docker-php-ext-configure gd --enable-gd --with-freetype --with-jpeg --with-webp; \
    docker-php-ext-install -j"$(nproc)" \
      bcmath \
      bz2 \
      calendar \
      exif \
      gd \
      gettext \
      iconv \
      intl \
      mbstring \
      mysqli \
      pcntl \
      pdo_mysql \
      soap \
      sockets \
      xsl \
      zip; \
    CFLAGS="-O2 -DXtOffsetOf=offsetof" pie install --no-interaction --skip-enable-extension imagick/imagick; \
    pie install --no-interaction --skip-enable-extension phpredis/phpredis; \
    pie install --no-interaction --skip-enable-extension xdebug/xdebug || \
      pie install --no-interaction --skip-enable-extension xdebug/xdebug:@alpha; \
    docker-php-ext-enable imagick redis xdebug; \
    docker-php-source delete; \
    find "$(php-config --extension-dir)" -name '*.so' -exec ldd {} \; \
      | awk '/=> \// { so = $3; sub("^/(usr/)?", "", so); if (so !~ /^local\//) print "*" so }' \
      | sort -u \
      | xargs -r dpkg-query --search \
      | cut -d: -f1 \
      | sort -u \
      | xargs -r apt-mark manual; \
    # Imagick loads its support for formats like SVG dynamically, so ldd doesn't find it \
    dpkg-query -W -f '${db:Status-Status} ${Package}\n' \
      | awk '/^installed libmagickcore-.*-extra$/ { print $2 }' \
      | xargs apt-mark manual; \
    apt-mark auto $buildDeps; \
    apt-get purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=true; \
    rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* /root/.pie /root/.config/pie; \
    # Fail when an extension can't be loaded, as PHP itself only shows a warning \
    if php -v 2>&1 | grep -i 'warning'; then exit 1; fi

# PHP settings. Projects can override these in .docker/conf/php-site.ini
RUN { \
        echo 'memory_limit = 512M'; \
        echo 'upload_max_filesize = 100M'; \
        echo 'post_max_size = 110M'; \
    } > /usr/local/etc/php/conf.d/limits.ini
# see https://www.php.net/manual/en/opcache.installation.php
RUN { \
        echo 'opcache.memory_consumption = 256'; \
        echo 'opcache.interned_strings_buffer = 16'; \
        echo 'opcache.max_accelerated_files = 20000'; \
        echo 'opcache.revalidate_freq = 2'; \
    } > /usr/local/etc/php/conf.d/opcache-recommended.ini
RUN { \
        echo 'error_reporting = 4339'; \
        echo 'display_errors = Off'; \
        echo 'display_startup_errors = Off'; \
        echo 'log_errors = On'; \
        echo 'error_log = /dev/stderr'; \
        echo 'log_errors_max_len = 1024'; \
        echo 'ignore_repeated_errors = On'; \
        echo 'ignore_repeated_source = Off'; \
        echo 'html_errors = Off'; \
    } > /usr/local/etc/php/conf.d/error-logging.ini
# The XDEBUG_MODE environment variable takes precedence over xdebug.mode
RUN { \
        echo 'xdebug.mode = debug'; \
        echo 'xdebug.discover_client_host = false'; \
        echo 'xdebug.client_host = host.docker.internal'; \
        echo 'xdebug.start_with_request = trigger'; \
        echo 'xdebug.idekey = PHPSTORM'; \
    } >> /usr/local/etc/php/conf.d/docker-php-ext-xdebug.ini

RUN a2enmod rewrite headers expires ssl

# Copy supervisor config
COPY config/supervisor/supervisord.conf /etc/supervisord.conf

# Copy the config for the SSL certificate for *.localhost. The entrypoint generates a certificate for each container.
COPY config/ssl/localhost.ext /etc/ssl/localhost.ext

#
# Install Composer
#
RUN curl -fsSL https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer

#
# Install the latest NodeJS LTS version, with corepack (for Yarn) and n
#
RUN curl -fsSL https://deb.nodesource.com/setup_lts.x | bash - && \
    apt-get install -y nodejs && \
    npm install -g corepack n && \
    corepack enable && \
    node --version && \
    rm -rf /var/lib/apt/lists/* /root/.npm

#
# Set up the www-data user, which is the default user of this image
#
# - Allow passwordless sudo. This image is meant for local development only.
# - Load the .bashrc that projects mount at /root/.bashrc, ignoring Windows line endings. This requires /root to be
#   accessible (but not listable) by other users.
# - Trust the html folder for all users to suppress git's "dubious ownership" warnings
#
RUN echo 'www-data ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/www-data && \
    chmod 0440 /etc/sudoers.d/www-data && \
    chmod 711 /root && \
    printf '%s\n' '[ -r /root/.bashrc ] && . <(tr -d "\r" < /root/.bashrc)' > /home/www-data/.bashrc && \
    chown www-data:www-data /home/www-data/.bashrc && \
    git config --system --add safe.directory /var/www/html

#
# Setup entrypoint
#
COPY config/docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN sed -i 's/\r$//' /usr/local/bin/docker-entrypoint.sh && \
    chmod +x /usr/local/bin/docker-entrypoint.sh

# From here on, everything runs as www-data. The entrypoint uses sudo to start supervisord as root.
USER www-data

#
# Install Laravel installer
#
RUN composer global require laravel/installer && \
    composer clear-cache

ENV PATH="$PATH:/home/www-data/.config/composer/vendor/bin"

# Download the default Yarn version and the latest Yarn 4 version, so they are available right away
RUN mkdir /tmp/yarn && \
    cd /tmp/yarn && \
    yarn --version && \
    yarn set version stable && \
    yarn set version 4.x && \
    yarn --version && \
    rm -rf /tmp/yarn

EXPOSE 80 443

# The Apache base image uses SIGWINCH, which supervisord ignores
STOPSIGNAL SIGTERM

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]

# Let supervisord start apache
CMD ["/usr/bin/supervisord", "-c", "/etc/supervisord.conf"]
