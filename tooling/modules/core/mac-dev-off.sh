#!/bin/sh
# MENU-HIDE: 1
# MENU-TITLE: Mac Dev & Debug Mode: OFF
# MENU-DESC: Closes the Mac Dev hotspot + web server and restarts Wireless Android Auto.
NDG_NO_SBUS=1 . "$(dirname "$0")/../_common.sh"
USB_ROOT="$USB_ROOT" NDG_CODE="$NDG_CODE" L="$L" sh "$(dirname "$0")/_mac_dev.sh" off
finish $?
