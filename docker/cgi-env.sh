#!/bin/sh
# Print a lighttpd setenv block holding every APP_*, DB_*, SESSION_*,
# ARGON_*, CACHE_* and SANCTUM_* variable the container was started
# with, so the CGI program sees them. Run by include_shell when
# lighttpd starts.
printf 'setenv.add-environment = (\n'
env | grep -E '^(APP|DB|SESSION|ARGON|CACHE|SANCTUM)_[A-Z0-9_]*=' | while IFS='=' read -r name value; do
    # lighttpd strings are double-quoted: escape \ and "
    value=$(printf '%s' "$value" | sed 's/\\/\\\\/g; s/"/\\"/g')
    printf '    "%s" => "%s",\n' "$name" "$value"
done
printf ')\n'
