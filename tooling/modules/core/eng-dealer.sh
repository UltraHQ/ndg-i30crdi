#!/bin/sh
# MENU-HIDE: 1
# MENU-TITLE: Open Dealer Mode
# MENU-DESC: Opens Hyundai/LG Dealer Mode without PIN (DTC fault codes, GPS & sensor status, SW history; RAM-only).
NDG_NO_SBUS=1 . "$(dirname "$0")/../_common.sh"
exec sh "$NDG_MODS/core/_eng_launch.sh" dealer
