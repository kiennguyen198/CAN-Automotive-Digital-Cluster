#!/bin/sh
set -eu
cd "$(dirname "$0")"
compat="$PWD/.qt-webengine/usr/lib/$(uname -m)-linux-gnu"
if [ -d "$compat" ]; then
    export LD_LIBRARY_PATH="$compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
exec .venv/bin/python app.py "$@"
