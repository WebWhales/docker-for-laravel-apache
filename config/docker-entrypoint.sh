#!/bin/sh

set -e

#
# The image runs as www-data by default, but installing Node and running supervisord requires root
#
if [ "$(id -u)" -ne 0 ]; then
  exec sudo -E -H "$0" "$@"
fi

#
# Install another node version if specified as an environment variable. When that fails, for example because there is no
# internet connection, continue with the version that is already installed.
#
if [ -n "${NODE_VERSION:-}" ]; then
  current="$(node -v 2>/dev/null || true)"
  need_install=1

  case "$NODE_VERSION" in
    lts|stable|latest)
      need_install=1
      ;;
    v*.*.*|*.*.*)
      case "$NODE_VERSION" in
        v*) desired="$NODE_VERSION" ;;
        *) desired="v$NODE_VERSION" ;;
      esac

      if [ "$current" = "$desired" ]; then
        need_install=0
      fi
      ;;
    *)
      if printf '%s' "$current" | grep -q "^v${NODE_VERSION}\\."; then
        need_install=0
      fi
      ;;
  esac

  if [ "$need_install" -eq 1 ]; then
    if timeout 300 n "$NODE_VERSION"; then
      corepack enable >/dev/null 2>&1 || true
    else
      echo "WARNING: could not install Node version '$NODE_VERSION', using $(node -v) instead" >&2
    fi
  fi
fi

#
# Generate an SSL certificate for *.localhost, unless there already is one. This is done here instead of in the image,
# so every container has its own private key.
#
if [ ! -s /etc/ssl/localhost.crt ] || [ ! -s /etc/ssl/localhost.key ]; then
  if ! output="$(openssl req -x509 \
    -out /etc/ssl/localhost.crt \
    -keyout /etc/ssl/localhost.key \
    -newkey rsa:2048 -nodes -sha256 -days 825 \
    -subj "/C=NL/ST=Zuid-Holland/O=Localhost/CN=localhost" \
    -extensions EXT \
    -config /etc/ssl/localhost.ext 2>&1)"; then
    echo "WARNING: could not generate an SSL certificate: $output" >&2
  fi
fi

exec "$@"
