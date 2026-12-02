#!/bin/sh
# Create any table that doesn't exist yet (a new volume is empty),
# then start the web server
set -e
cd /app
./docker/hide-libxml-warning.sh ./artisan migrate
exec "$@"
