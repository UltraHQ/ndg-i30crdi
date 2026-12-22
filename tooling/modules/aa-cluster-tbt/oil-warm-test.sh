#!/bin/sh
# MENU-HIDE: 1   (triggered by the "Test" button on Engine / Oil Temp page)
# MENU-TITLE: Oil warm alert: test notification
# MENU-DESC: Triggers the auto-dismissing screen banner, optional beep (when OIL_WARM_BEEP=1) and 8 s cluster warm text. RAM-only.
set +e
L=${NDG_LOG:-/dev/null}
TGT=$(sed -n 's/^OIL_WARM_ALERT=\([0-9]*\).*/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | head -n 1)
[ "${TGT:-0}" -ge 70 ] 2>/dev/null || TGT=90
printf '%s|%s\n' "$(date +%s 2>/dev/null || echo 1)" "$TGT" > /tmp/.ndg_oil_warm_banner 2>/dev/null
printf '%s\n' "$TGT" > /tmp/.ndg_oil_warm_test 2>/dev/null
if grep -q '^OIL_WARM_BEEP=1' /tmp/.ndg_settings.conf 2>/dev/null; then
  dbus-send --system --type=method_call --dest=com.lge.car.micom /com/lge/car/micom com.lge.car.micom.audio.SetBeepPlay array:byte:0x00 >/dev/null 2>&1
fi
echo "oil-warm-test: triggered banner + cluster text (${TGT} C)" >>"$L"
exit 0
