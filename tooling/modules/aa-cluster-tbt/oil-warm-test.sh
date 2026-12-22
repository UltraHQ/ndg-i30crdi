#!/bin/sh
# MENU-HIDE: 1   (triggered by the "Test" button on Engine / Oil Temp page)
# MENU-TITLE: Oil warm alert: test notification
# MENU-DESC: Triggers the system-wide top-bar OSD (works over Android Auto), Hub banner, and optional ALSA chime (when OIL_WARM_BEEP=1). RAM-only.
set +e
L=${NDG_LOG:-/dev/null}
TGT=$(sed -n 's/^OIL_WARM_ALERT=\([0-9]*\).*/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | head -n 1)
[ "${TGT:-0}" -ge 70 ] 2>/dev/null || TGT=90
NDG_LOG="$L" sh "$(dirname "$0")/oil-osd.sh" "$TGT"
exit 0
