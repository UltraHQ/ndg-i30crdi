#!/bin/sh
# RAM-only live refresh of Factory N-Mode QML bind-mounts (used by Web OTA Update so updated N-Mode QMLs & ndgLive take effect without rebooting).
L="${L:-/dev/null}"
HSD=/tmp/.ndg_hs
MSTATE=/tmp/.ndg_menu.state
HERE_DIR="${NDG_CODE:-${USB_ROOT:-$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)}}"

is_mnt() { grep -q " $1 " /proc/mounts 2>/dev/null; }
unmnt() {
  _i=0
  while is_mnt "$1" && [ "$_i" -lt 4 ]; do
    umount "$1" 2>/dev/null || umount -l "$1" 2>/dev/null
    _i=$((_i + 1))
  done
}

[ -f "$HERE_DIR/homescreen-pages/hs_nmode_inject.qml" ] && [ -d /app/share/AppHomeScreen/qml_new2.0 ] || exit 0
mkdir -p "$HSD"
cp -f "$HERE_DIR"/homescreen-pages/Ndg*.qml "$HERE_DIR"/homescreen-pages/*.js "$HERE_DIR"/homescreen-pages/*.json "$HSD"/ 2>/dev/null || true

_mq=/app/share/AppHomeScreen/qml_new2.0/HomeScreen/main.qml
_mc="$HSD/main_qml_new2.0.qml"
unmnt "$_mq"
cp "$HERE_DIR/homescreen-pages/hs_nmode_inject.qml" /tmp/.ndg_hsnm.qml
if [ -f "$_mq" ] && ! grep -q ndgNModeBridgeLoader "$_mq" 2>/dev/null; then
  awk '/^}$/&&!d{while((getline l < "/tmp/.ndg_hsnm.qml")>0)print l; close("/tmp/.ndg_hsnm.qml"); d=1}{print}' "$_mq" > "$_mc"
  NMN=$(grep -c ndgNModeBridgeLoader "$_mc"); NML=$(wc -l < "$_mc"); NMO=$(wc -l < "$_mq")
  if [ "$NMN" -ge 1 ] && [ "$NML" -gt "$NMO" ] && [ "$(tail -n1 "$_mc")" = "}" ]; then
    mount --bind "$_mc" "$_mq" 2>>"$L" && echo "$_mq" >> "$MSTATE"
  fi
fi

for _gf in \
  NMode/Q_Nmode_GForce.qml \
  NMode/Gauges/GForce.qml \
  NMode/GForce/Q_NMode_GForce.qml \
  NMode/Component/trackWidgetCommon/Q_GForce_Widget.qml \
  NMode/Component/Q_MainScreen_WidgetItem_Racing.qml; do
  _gq="/app/share/AppHomeScreen/qml_new2.0/$_gf"
  _gc="$HSD/gf_$(basename "$_gf")"
  unmnt "$_gq"
  if [ -f "$_gq" ]; then
    sed -e 's/AppNModeModel\.currentLatAccelGForce/((typeof ndgLive !== "undefined" \&\& ndgLive.active) ? ndgLive.latG : AppNModeModel.currentLatAccelGForce)/g' \
        -e 's/AppNModeModel\.currentLongAccelGForce/((typeof ndgLive !== "undefined" \&\& ndgLive.active) ? ndgLive.lonG : AppNModeModel.currentLongAccelGForce)/g' \
        -e 's/AppNModeModel\.curGForceValue/((typeof ndgLive !== "undefined" \&\& ndgLive.active) ? ndgLive.gPt : AppNModeModel.curGForceValue)/g' \
        -e 's/AppNModeModel\.curVehicleSpeed/((typeof ndgLive !== "undefined" \&\& ndgLive.active) ? ndgLive.spdKmh : AppNModeModel.curVehicleSpeed)/g' \
        "$_gq" > "$_gc"
    [ -s "$_gc" ] && mount --bind "$_gc" "$_gq" 2>>"$L" && echo "$_gq" >> "$MSTATE"
  fi
done

for _nw in \
  NMode/Main_Screen_N_Mode.qml \
  NMode/Component/trackWidgetCommon/Q_Turbo_Widget.qml \
  NMode/Component/trackWidgetCommon/Q_Power_Widget.qml \
  NMode/Component/trackWidgetCommon/Q_Torque_Widget.qml \
  NMode/Component/trackWidgetCommon/Q_Speed_Widget.qml \
  NMode/Component/trackWidgetCommon/Q_SpeedGearRPM_Widget.qml \
  NMode/SpeedGearRPM/Q_NMode_SpeedGearRPM.qml; do
  _nq="/app/share/AppHomeScreen/qml_new2.0/$_nw"
  _nc="$HSD/nw_$(basename "$_nw")"
  unmnt "$_nq"
  if [ -f "$_nq" ]; then
    sed -e 's/AppNModeModel\.recentValueTurbo/((typeof ndgLive !== "undefined" \&\& ndgLive.active) ? ndgLive.turboKpa : AppNModeModel.recentValueTurbo)/g' \
        -e 's/AppNModeModel\.recentValuePower/((typeof ndgLive !== "undefined" \&\& ndgLive.active) ? ndgLive.powerPs : AppNModeModel.recentValuePower)/g' \
        -e 's/AppNModeModel\.recentValueTorque/((typeof ndgLive !== "undefined" \&\& ndgLive.active) ? ndgLive.torqueNm : AppNModeModel.recentValueTorque)/g' \
        -e 's/AppNModeModel\.recentValueSpeed/((typeof ndgLive !== "undefined" \&\& ndgLive.active) ? ndgLive.spdKmh : AppNModeModel.recentValueSpeed)/g' \
        "$_nq" > "$_nc"
    [ -s "$_nc" ] && mount --bind "$_nc" "$_nq" 2>>"$L" && echo "$_nq" >> "$MSTATE"
  fi
done

_gcq=/app/share/AppHomeScreen/qml_new2.0/NMode/GForce/QChartGForce.qml
unmnt "$_gcq"
if [ -f "$HSD/NdgGForceChart.qml" ] && [ -f "$_gcq" ]; then
  mount --bind "$HSD/NdgGForceChart.qml" "$_gcq" 2>>"$L" && echo "$_gcq" >> "$MSTATE"
fi

# If N-Mode is auto-enabled or already unlocked in this session, reload AppHomeScreen so the newly bound QMLs load immediately
_nma=$(sed -n 's/^NMODE_AUTO=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
if [ "$_nma" = "1" ] || [ -f /tmp/.ndg_nmode/unlocked.pid ]; then
  rm -f /tmp/.ndg_nmode/unlocked.pid
  [ -f "$HERE_DIR/modules/n-mode/unlock.sh" ] && NDG_CODE="$HERE_DIR" USB_ROOT="$HERE_DIR" sh "$HERE_DIR/modules/n-mode/unlock.sh" >/dev/null 2>&1 || true
fi
exit 0
