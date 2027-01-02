#!/bin/sh
# Name: Heat Pump
# Author: fujitsu-legacy
# DontUseFBInk

export HEATPUMP_AUTOOPEN=1
if [ -x /mnt/us/koreader/koreader.sh ]; then
    /mnt/us/koreader/koreader.sh --asap
else
    echo "KOReader is not installed"
    exit 1
fi
