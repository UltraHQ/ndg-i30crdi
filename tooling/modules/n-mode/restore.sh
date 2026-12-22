#!/bin/sh
# MENU-HIDE: 1   (N Mode hub page)
# MENU-TITLE: N Mode: restore stock (RAM-only)
# MENU-DESC: Restores the original MICOM_STATUS_MESSAGE byte and reloads AppHomeScreen so Factory N Mode is turned off without waiting for a reboot.
. "$(dirname "$0")/../_common.sh"
. "$(dirname "$0")/_nmode.sh"

sec "S0 restore MICOM_STATUS_MESSAGE"
nmode_stage || { echo "REFUSED: bin/ndg_nmode_shm missing" >>"$L"; sync; exit 3; }
"$NMB" restore >>"$L" 2>&1 || { echo "REFUSED: could not restore MICOM_STATUS_MESSAGE" >>"$L"; sync; exit 4; }
rm -f "$NMPID"

sec "S1 reload AppHomeScreen"
nmode_reload_app AppHomeScreen || true
[ -n "$(pidof AppOSDManager 2>/dev/null)" ] && nmode_reload_app AppOSDManager >/dev/null 2>&1 || true
"$NMB" status >>"$L" 2>&1 || true
echo "RESULT: Factory N Mode restored to stock" >>"$L"
sync; exit 0
