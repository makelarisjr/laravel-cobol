#!/bin/sh
# Print a lighttpd setenv block holding every APP_*, AUTH_*, DB_*,
# SESSION_*, ARGON_*, CACHE_*, SANCTUM_*, LOG_* and QUEUE_* variable
# the container was started with, so the CGI program sees them. Run
# by include_shell when lighttpd starts.
printf 'setenv.add-environment = (\n'
env | grep -E '^(APP|AUTH|DB|SESSION|ARGON|CACHE|SANCTUM|LOG|QUEUE)_[A-Z0-9_]*=' | while IFS='=' read -r name value; do
    # lighttpd strings are double-quoted: escape \ and "
    value=$(printf '%s' "$value" | sed 's/\\/\\\\/g; s/"/\\"/g')
    printf '    "%s" => "%s",\n' "$name" "$value"
done
printf ')\n'
