#!/bin/sh
# Shared RAM-only launcher for Hyundai/LG Engineering Mode & Dealer Mode (PIN-free + non-SOP dev menu unlock).
# Never modifies /app or /rw_data persistently; bind-mount is recorded in /tmp/.ndg_mounts for clean unplug teardown.
MODE="${1:-eng}"
L="${L:-/dev/null}"
SRC=/app/share/AppEngineerMode/qml
DST=/tmp/.ndg_eng_qml
MSTATE=/tmp/.ndg_mounts

is_mnt() { grep -Fq " $1 " /proc/mounts 2>/dev/null; }

get_sbus() {
  _hp=$(pidof AppHomeScreen 2>/dev/null | cut -d' ' -f1)
  _sb=""
  [ -n "$_hp" ] && _sb=$(tr '\0' '\n' < "/proc/$_hp/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -n 1)
  [ -z "$_sb" ] && [ -f /tmp/session_appmgr.env ] && _sb=$(sed -n 's/^export DBUS_SESSION_BUS_ADDRESS=//p;s/^DBUS_SESSION_BUS_ADDRESS=//p' /tmp/session_appmgr.env 2>/dev/null | head -n 1)
  printf '%s' "$_sb"
}

if [ ! -d "$SRC" ]; then
  echo "eng-launch: $SRC missing on this firmware" >>"$L"
  exit 1
fi

if ! is_mnt "$SRC"; then
  rm -rf "$DST"
  cp -a "$SRC" "$DST" 2>>"$L" || { echo "eng-launch: copy to $DST failed" >>"$L"; exit 1; }
  # 1. Unlock hidden non-SOP developer pages (MicGain, ECNR, WiFiDebugScreen, SystemConfig, Diagnosis, Hardware)
  find "$DST" -type f -name '*.qml' -exec sed -i 's/AppEngineerModeEngine\.checkSOPVersion()/false/g' {} + 2>>"$L"
  # 2. Bypass 8-digit rotating PIN keypad + warning popup directly into requested mode (/tmp/.ndg_eng_mode)
  KP="$DST/AppEngineerMode_PinCodeKeypad.qml"
  if [ -f "$KP" ]; then
    cat > /tmp/.ndg_eng_snippet.qml <<'EOF'
    Timer {
        id: ndgEngAutoEnter
        interval: 40; repeat: false; running: true
        onTriggered: {
            var x = new XMLHttpRequest()
            x.onreadystatechange = function() {
                if (x.readyState !== XMLHttpRequest.DONE) return
                var m = (x.responseText || "").replace(/^\s+|\s+$/g, "")
                clearLimitPassword()
                if (m === "dealer") {
                    Global.nEngineerAppMode = QEnum.APP_MODE_DEALER
                    Global.strMainViewState = "Main"
                    Global.setMainAppScreen("Dealer", false)
                } else {
                    Global.nEngineerAppMode = QEnum.APP_MODE_ENGINEER
                    Global.strMainViewState = "Main"
                    Global.setMainAppScreen("EngineerModeMain", true)
                }
            }
            try { x.open("GET", "file:///tmp/.ndg_eng_mode", true); x.send() } catch (e) {}
        }
    }
}
EOF
    awk '
      { lines[NR] = $0 }
      /^}[[:space:]]*(\/\/.*)?$/ { last_brace = NR }
      END {
        for (i = 1; i <= NR; i++) {
          if (i == last_brace) {
            while ((getline l < "/tmp/.ndg_eng_snippet.qml") > 0) print l
            close("/tmp/.ndg_eng_snippet.qml")
          } else {
            print lines[i]
          }
        }
      }
    ' "$KP" > "$KP.new" && mv -f "$KP.new" "$KP"
    rm -f /tmp/.ndg_eng_snippet.qml
  fi
  if mount --bind "$DST" "$SRC" 2>>"$L"; then
    echo "$SRC" >> "$MSTATE"
    echo "eng-launch: bound non-SOP PIN-free QML tree onto $SRC" >>"$L"
  else
    echo "eng-launch: mount --bind onto $SRC failed" >>"$L"
    exit 1
  fi
fi

printf '%s\n' "$MODE" > /tmp/.ndg_eng_mode

# Close NDG Admin overlay on AppHomeScreen if open so AppEngineerMode is unobstructed
printf 'close %s\n' "$(date +%s 2>/dev/null || echo 1)" > /tmp/.ndg_key_cmd.tmp && mv -f /tmp/.ndg_key_cmd.tmp /tmp/.ndg_key_cmd

SBUS=$(get_sbus)
if [ -z "$SBUS" ]; then
  echo "eng-launch: session D-Bus address not found" >>"$L"
  exit 1
fi

# Terminate any stale AppEngineerMode instance so PinCodeKeypad re-evaluates /tmp/.ndg_eng_mode cleanly
if pidof AppEngineerMode >/dev/null 2>&1; then
  DBUS_SESSION_BUS_ADDRESS="$SBUS" dbus-send --session --dest=com.lge.hyundai.avn.appmanager /Information \
    com.lge.avn.appmanager.info.hide_engineermode >/dev/null 2>&1
  killall AppEngineerMode >/dev/null 2>&1
  sleep 0.25 2>/dev/null || sleep 1
fi

DBUS_SESSION_BUS_ADDRESS="$SBUS" dbus-send --session --print-reply --reply-timeout=2000 \
  --dest=com.lge.hyundai.avn.appmanager /Information \
  com.lge.avn.appmanager.info.show_engineermode >>"$L" 2>&1

(
  sleep 0.35 2>/dev/null || sleep 1
  DBUS_SESSION_BUS_ADDRESS="$SBUS" dbus-send --session --dest=com.lge.hyundai.avn.appmanager /transition \
    com.lge.avn.appmanager.screentransition.request int32:0 int32:301 >/dev/null 2>&1
) >/dev/null 2>&1 </dev/null &

echo "eng-launch: launched AppEngineerMode (mode=$MODE, non-SOP=true, PIN-bypass=true)" >>"$L"
exit 0
