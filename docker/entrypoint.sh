#!/bin/sh
# Create any table that doesn't exist yet (a new volume is empty),
# and the log's directory (a volume from an older image lacks it),
# then start the web server
set -e
cd /app
mkdir -p storage/logs
./docker/hide-libxml-warning.sh ./artisan migrate
exec "$@"
