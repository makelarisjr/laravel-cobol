# ===============================================================
# Laravel COBOL on Debian 13: GnuCOBOL 3.2 builds the app, lighttpd
# serves it over CGI.
#
#   docker build -t laravel-cobol .
#   docker run -p 8080:8080 -v laravel-cobol-storage:/app/storage laravel-cobol
#
# The image is only built if the feature tests pass.
# ===============================================================

# --- Build -----------------------------------------------------
FROM debian:trixie-slim AS build

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        gnucobol3 libc6-dev libsodium-dev make \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src
COPY . .
RUN make && ./artisan test

# --- Run -------------------------------------------------------
FROM debian:trixie-slim

# libcob is the GnuCOBOL runtime the programs are linked against,
# libsodium the library that hashes passwords, and curl (with the
# CA certificates https needs) what the HTTP client sends requests with
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates curl libcob4t64 libsodium23 lighttpd \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Only what runs: the programs, and the files they read. Owned by
# root, so the web server can't change them. public/ is the document
# root, so it gets the front controller and the CSS, not index.cbl.
COPY --from=build /src/public/index.cgi ./public/
COPY --from=build /src/public/css ./public/css
COPY --from=build /src/artisan ./artisan
COPY --from=build /src/routes ./routes
COPY --from=build /src/resources ./resources
COPY --from=build /src/bootstrap/middleware.txt ./bootstrap/
COPY --from=build /src/database ./database
COPY docker/lighttpd.conf /etc/lighttpd/lighttpd.conf
COPY docker/cgi-env.sh docker/entrypoint.sh docker/hide-libxml-warning.sh ./docker/

# storage/ is the only place the app writes: tables, sessions, rate
# limits, the maintenance flag and the log
RUN mkdir -p storage/database storage/framework/sessions \
        storage/framework/cache storage/logs \
    && chown -R www-data:www-data storage
VOLUME /app/storage

USER www-data
EXPOSE 8080
ENTRYPOINT ["/app/docker/entrypoint.sh"]
CMD ["lighttpd", "-D", "-f", "/etc/lighttpd/lighttpd.conf"]
