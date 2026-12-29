#!/bin/sh
# MENU-HIDE: 1
# MENU-TITLE: Mac Dev & Debug Mode: ON
# MENU-DESC: Disconnects Wireless Android Auto and opens a dedicated 2.4 GHz Mac hotspot (i30-MacDev) with the desktop web console on http://10.10.0.1.
. "$(dirname "$0")/../_common.sh"
USB_ROOT="$USB_ROOT" NDG_CODE="$NDG_CODE" L="$L" sh "$(dirname "$0")/_mac_dev.sh" on
finish $?
