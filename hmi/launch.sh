#!/bin/sh
set -eu
cd "$(dirname "$0")"
compat="$PWD/.qt-webengine/usr/lib/$(uname -m)-linux-gnu"
if [ -d "$compat" ]; then
    export LD_LIBRARY_PATH="$compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
widevine=/opt/WidevineCdm/gmp-widevinecdm/latest/libwidevinecdm.so
if [ -r "$widevine" ]; then
    case "${QTWEBENGINE_CHROMIUM_FLAGS:-}" in
        *--widevine-path=*) ;;
        *) export QTWEBENGINE_CHROMIUM_FLAGS="${QTWEBENGINE_CHROMIUM_FLAGS:+$QTWEBENGINE_CHROMIUM_FLAGS }--widevine-path=$widevine" ;;
    esac
fi
exec .venv/bin/python app.py "$@"
