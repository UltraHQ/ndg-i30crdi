#!/bin/sh
# MENU-HIDE: 1
# MENU-TITLE: Open Full Engineering Mode
# MENU-DESC: Opens Hyundai/LG Full Engineering Mode without PIN and unlocks hidden non-SOP developer menus (RAM-only).
NDG_NO_SBUS=1 . "$(dirname "$0")/../_common.sh"
exec sh "$NDG_MODS/core/_eng_launch.sh" eng
