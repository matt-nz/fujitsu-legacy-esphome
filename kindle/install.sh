#!/bin/sh
# Copy KOReader, launchers, and the heat-pump plugin onto a mounted Kindle.
# Does not print or copy the Home Assistant token.

set -eu

KINDLE_ROOT="${1:-/Volumes/Kindle}"
REPO_ROOT="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
KOREADER_SRC="${2:-/tmp/kindle-heatpump}"

if [ ! -d "$KINDLE_ROOT/documents" ]; then
    echo "Kindle is not mounted at $KINDLE_ROOT" >&2
    exit 1
fi

if [ ! -d "$KOREADER_SRC/koreader" ] || [ ! -d "$KOREADER_SRC/extensions/koreader" ]; then
    echo "Unpacked KOReader package not found at $KOREADER_SRC" >&2
    exit 1
fi

mkdir -p \
    "$KINDLE_ROOT/extensions" \
    "$KINDLE_ROOT/koreader/plugins" \
    "$KINDLE_ROOT/koreader/settings"

# Preserve existing KOReader settings if a previous install exists.
rsync -a "$KOREADER_SRC/koreader/" "$KINDLE_ROOT/koreader/"
rsync -a "$KOREADER_SRC/extensions/koreader/" "$KINDLE_ROOT/extensions/koreader/"
rsync -a "$REPO_ROOT/kindle/heatpump.koplugin/" "$KINDLE_ROOT/koreader/plugins/heatpump.koplugin/"
rsync -a "$REPO_ROOT/kindle/extensions/heatpump/" "$KINDLE_ROOT/extensions/heatpump/"
cp "$REPO_ROOT/kindle/settings/heatpump.lua" "$KINDLE_ROOT/koreader/settings/heatpump.lua"
cp "$REPO_ROOT/kindle/documents/HeatPump.sh" "$KINDLE_ROOT/documents/HeatPump.sh"
cp "$REPO_ROOT/kindle/documents/KOReader.sh" "$KINDLE_ROOT/documents/KOReader.sh"
chmod 755 \
    "$KINDLE_ROOT/documents/HeatPump.sh" \
    "$KINDLE_ROOT/documents/KOReader.sh" \
    "$KINDLE_ROOT/extensions/heatpump/bin/start.sh" \
    "$KINDLE_ROOT/koreader/koreader.sh"

echo "Copied KOReader, launchers, and heat-pump plugin to $KINDLE_ROOT"
echo "Copy the Home Assistant token to $KINDLE_ROOT/koreader/settings/heatpump.token separately."
