#!/bin/sh
# Run a program, dropping one known line from its error output and
# keeping its exit status:
#
#   Warning: program compiled against libxml 212 using older 209
#
# Debian 13's GnuCOBOL runtime was compiled against libxml2 2.12, but
# the libxml2 Debian ships is really 2.9.14 (2.12.7+really2.9.14), so
# every COBOL program prints that when it starts. It is harmless, but
# lighttpd would log it on every request. Other errors still get
# through. Not needed on Ubuntu 26.04, whose packages match.
#
# lighttpd runs the front controller through this (cgi.assign), and
# so does the entrypoint for ./artisan migrate.

# fd 3: the real standard output, for the program's response
exec 3>&1
status=$(
    {
        { "$@" 2>&1 >&3 3>&-; echo $? >&4; } \
            | grep -v '^Warning: program compiled against libxml ' >&2
    } 4>&1
)
exit "$status"
