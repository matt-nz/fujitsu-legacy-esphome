#!/bin/sh
# Launch KOReader fullscreen and open the heat-pump panel.

export HEATPUMP_AUTOOPEN=1
if [ -x /mnt/us/koreader/koreader.sh ]; then
    exec /mnt/us/koreader/koreader.sh --kual --asap
fi
echo "KOReader is not installed"
exit 1
