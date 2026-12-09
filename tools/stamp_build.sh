#!/bin/sh
# Обновляет const STAMP в scripts/build_info.gd: дата + короткий хеш HEAD.
set -e
cd "$(dirname "$0")/.."
STAMP="$(date +%Y.%m.%d)-$(git rev-parse --short=6 HEAD)"
FILE=scripts/build_info.gd
sed -E "s/^const STAMP: String = \".*\"/const STAMP: String = \"$STAMP\"/" "$FILE" > "$FILE.tmp"
mv "$FILE.tmp" "$FILE"
echo "build $STAMP"
