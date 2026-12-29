#!/bin/sh
# Dedicated RAM-only Mac Dev / Debug Hotspot + Web Console manager.
# - `on`:  cleanly disconnects & stops Wireless Android Auto (including StopListenSPP so the phone
#          cannot aggressively take over again), brings up a dedicated Mac-compatible 2.4 GHz (ch 6)
#          WPA2-CCMP SoftAP ("i30-MacDev" on 10.10.0.1/24, max_num_sta=8, ieee80211w=0, no dead DNS/GW
#          route so macOS skips Captive Portal delays and keeps iPhone USB tethering internet alive),
#          and starts ndg_web on http://10.10.0.1 (ports 80 & 8080).
# - `off`: stops ndg_web, tears down the Mac hotspot, and automatically restarts Wireless Android Auto
#          if AA_WIRELESS_AUTO=1.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
set +e

D=$(cd "$(dirname "$0")" && pwd)
NDG_MODS=$(cd "$D/.." && pwd)
NDG_CODE=$(cd "$NDG_MODS/.." && pwd)
USB_ROOT="${USB_ROOT:-$(cat /tmp/.ndg_stick_dir 2>/dev/null)}"
[ -n "$USB_ROOT" ] || USB_ROOT="$NDG_CODE"
L="${L:-/dev/null}"

ROOT=/run/ndg_macdev_ap
LOCK=/run/.ndg_macdev.lock
STATF=/tmp/.ndg_macdev_status
JSONF=/tmp/.ndg_macdev.json
WLAN=wlan0
IP=10.10.0.1

MAC_SSID=i30-MacDev
MAC_PSK=i30crdi2026
if [ -f "$USB_ROOT/ndg-macdev.conf" ]; then
  while IFS='=' read -r _k _v; do
    _v=$(printf '%s' "$_v" | tr -cd 'A-Za-z0-9._-')
    case "$_k" in
      SSID) [ -n "$_v" ] && [ "${#_v}" -le 32 ] && MAC_SSID="$_v" ;;
      PSK)  [ "${#_v}" -ge 8 ] && [ "${#_v}" -le 32 ] && MAC_PSK="$_v" ;;
    esac
  done < "$USB_ROOT/ndg-macdev.conf"
fi

tmo() {
  _t=$1; shift
  "$@" & _p=$!
  ( sleep "$_t"; kill -9 "$_p" 2>/dev/null ) >/dev/null 2>&1 & _w=$!
  wait "$_p" 2>/dev/null; _r=$?
  { kill "$_w"; wait "$_w"; } >/dev/null 2>&1
  return "$_r"
}

lock() {
  _n=0
  while ! mkdir "$LOCK" 2>/dev/null; do
    _p=$(cat "$LOCK/pid" 2>/dev/null)
    [ -n "$_p" ] && [ -d "/proc/$_p" ] || { rm -rf "$LOCK"; continue; }
    _n=$((_n + 1))
    [ "$_n" -lt 350 ] || { echo "mac-dev lock timeout (pid $_p)" >>"$L"; exit 1; }
    sleep 0.1
  done
  echo $$ > "$LOCK/pid"
  trap 'rm -rf "$LOCK"' EXIT
  trap 'exit 1' HUP INT TERM
}

write_state() {
  # $1=mode $2=band $3=ch $4=web $5=clients $6=msg
  _m="$1"; _b="${2:--}"; _c="${3:--}"; _w="${4:-0}"; _cl="${5:-0}"; _msg="$6"
  printf 'mode=%s\nssid=%s\npsk=%s\nband=%s\nch=%s\nip=%s\nweb=%s\nclients=%s\nmsg=%s\n' \
    "$_m" "$MAC_SSID" "$MAC_PSK" "$_b" "$_c" "$IP" "$_w" "$_cl" "$_msg" > "$STATF.tmp" && mv -f "$STATF.tmp" "$STATF"
  _jmsg=$(printf '%s' "$_msg" | tr -d '"\\' | tr -d '[:cntrl:]')
  printf '{"mode":"%s","ssid":"%s","psk":"%s","band":"%s","ch":"%s","ip":"%s","web":%s,"clients":%s,"msg":"%s"}\n' \
    "$_m" "$MAC_SSID" "$MAC_PSK" "$_b" "$_c" "$IP" "$_w" "$_cl" "$_jmsg" > "$JSONF.tmp" && mv -f "$JSONF.tmp" "$JSONF"
}

find_bb() {
  for _b in \
    "$NDG_CODE/bin/ndg_busybox" \
    /tmp/.ndg_rt/bin/ndg_busybox \
    "$USB_ROOT/bin/ndg_busybox" \
    /tmp/.ndg_code/bin/ndg_busybox \
    /run/.ndg_aa_bin/busybox \
    /tmp/.ndg_aa_bin/busybox
  do
    [ -s "$_b" ] && { echo "$_b"; return 0; }
  done
  return 1
}

pids_of() {
  for _q in $(pidof "$1" 2>/dev/null); do
    case "$(tr '\000' ' ' 2>/dev/null <"/proc/$_q/cmdline")" in
      *"$2"*) echo "$_q" ;;
    esac
  done
}

fw_mac_open() {
  command -v iptables >/dev/null 2>&1 || return 0
  iptables -C INPUT -i "$WLAN" -p udp --dport 67 -j ACCEPT 2>/dev/null || \
    iptables -I INPUT 1 -i "$WLAN" -p udp --dport 67 -j ACCEPT 2>/dev/null || true
  iptables -C INPUT -i "$WLAN" -s 10.10.0.0/24 -p icmp -j ACCEPT 2>/dev/null || \
    iptables -I INPUT 1 -i "$WLAN" -s 10.10.0.0/24 -p icmp -j ACCEPT 2>/dev/null || true
  # Fast-reject port 53 so macOS never hangs 30 s waiting on dropped DNS queries
  iptables -C INPUT -i "$WLAN" -s 10.10.0.0/24 -p udp --dport 53 -j REJECT 2>/dev/null || \
    iptables -I INPUT 1 -i "$WLAN" -s 10.10.0.0/24 -p udp --dport 53 -j REJECT 2>/dev/null || true
  iptables -C INPUT -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 53 -j REJECT --reject-with tcp-reset 2>/dev/null || \
    iptables -I INPUT 1 -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 53 -j REJECT --reject-with tcp-reset 2>/dev/null || true
}

fw_mac_close() {
  command -v iptables >/dev/null 2>&1 || return 0
  while iptables -D INPUT -i "$WLAN" -p udp --dport 67 -j ACCEPT 2>/dev/null; do :; done
  while iptables -D INPUT -i "$WLAN" -s 10.10.0.0/24 -p icmp -j ACCEPT 2>/dev/null; do :; done
  while iptables -D INPUT -i "$WLAN" -s 10.10.0.0/24 -p udp --dport 53 -j REJECT 2>/dev/null; do :; done
  while iptables -D INPUT -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 53 -j REJECT --reject-with tcp-reset 2>/dev/null; do :; done
}

stop_projections() {
  # 1. Stop Wireless Android Auto cleanly (also calls StopListenSPP so the phone stops reconnecting)
  if [ -f "$NDG_MODS/android-auto/_aa_state.sh" ]; then
    . "$NDG_MODS/android-auto/_aa_state.sh"
    touch "$AA_STOPF" 2>/dev/null
    if [ -n "$(aa_owner_pid)" ] && [ -f "$NDG_MODS/android-auto/wireless-stop.sh" ]; then
      echo "mac-dev: stopping Wireless Android Auto..." >>"$L"
      tmo 24 sh "$NDG_MODS/android-auto/wireless-stop.sh" >>"$L" 2>&1
    fi
    _op=$(aa_owner_pid)
    if [ -n "$_op" ]; then
      echo "mac-dev: forcing remaining wireless.sh pid $_op down" >>"$L"
      kill "$_op" 2>/dev/null; sleep 1; kill -9 "$_op" 2>/dev/null
      rm -f "$AA_LOCKP"
    fi
  fi
  # Ensure Bluetooth ListenSPP for AA is closed so the phone doesn't keep triggering AA
  if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    tmo 3 dbus-send --session --type=method_call --print-reply --reply-timeout=1500 \
      --dest=org.bluez.Adapter.Adapter.v2_0_lge1 /lge1 \
      org.bluez.Adapter.Adapter.v2_0.StopListenSPP \
      string:"4DE17A00-52CB-11E6-BDF4-0800200C9A66" string:"Android Auto" >/dev/null 2>&1
  fi
  # 2. Stop CarPlay worker if present
  _cp=$(cat /tmp/.ndg_carplay.pid 2>/dev/null)
  if [ -n "$_cp" ] && [ -d "/proc/$_cp" ] && [ -f "$NDG_MODS/carplay/stop.sh" ]; then
    tmo 12 sh "$NDG_MODS/carplay/stop.sh" >>"$L" 2>&1
  fi
  # 3. Release any remaining shared projection AP owners
  if [ -f "$NDG_MODS/android-auto/projection-ap.sh" ]; then
    tmo 8 sh "$NDG_MODS/android-auto/projection-ap.sh" release aa >>"$L" 2>&1
    tmo 8 sh "$NDG_MODS/android-auto/projection-ap.sh" release carplay >>"$L" 2>&1
  fi
  if [ -d /run/ndg_projection_ap ]; then
    [ -f /run/ndg_projection_ap/udhcpd.pid ] && kill "$(cat /run/ndg_projection_ap/udhcpd.pid 2>/dev/null)" 2>/dev/null
    [ -f /run/ndg_projection_ap/wpa.pid ] && kill "$(cat /run/ndg_projection_ap/wpa.pid 2>/dev/null)" 2>/dev/null
    rm -rf /run/ndg_projection_ap
  fi
}

mac_ap_down() {
  rm -f "$ROOT/active"
  if [ -f "$ROOT/guard.pid" ]; then
    _gp=$(cat "$ROOT/guard.pid" 2>/dev/null)
    [ -n "$_gp" ] && kill "$_gp" 2>/dev/null
    rm -f "$ROOT/guard.pid"
  fi
  [ -f "$ROOT/udhcpd.pid" ] && kill "$(cat "$ROOT/udhcpd.pid" 2>/dev/null)" 2>/dev/null
  [ -f "$ROOT/wpa.pid" ] && kill "$(cat "$ROOT/wpa.pid" 2>/dev/null)" 2>/dev/null
  for _p in $(pids_of wpa_supplicant "$ROOT/wpa.conf") $(pids_of busybox "$ROOT/udhcpd.conf") $(pids_of ndg_busybox "$ROOT/udhcpd.conf") $(pids_of udhcpd "$ROOT/udhcpd.conf"); do
    kill "$_p" 2>/dev/null
  done
  fw_mac_close
  ip addr flush dev "$WLAN" 2>/dev/null
  ip link set "$WLAN" down 2>/dev/null
  iw dev "$WLAN" set type managed 2>/dev/null
  ip link set "$WLAN" up 2>/dev/null
  rm -rf "$ROOT"
}

try_ap_chan() {
  # $1=band_label $2=ch $3=freq $4=country $5=wl_chanspec
  _bl="$1"; _ch="$2"; _freq="$3"; _ctry="$4"; _cs="$5"
  command -v wl >/dev/null 2>&1 && {
    tmo 4 wl -i "$WLAN" country "$_ctry" >/dev/null 2>&1
    tmo 4 wl -i "$WLAN" chanspec "$_cs" >/dev/null 2>&1
  }
  ip link set "$WLAN" down 2>/dev/null
  iw dev "$WLAN" set type __ap 2>/dev/null || return 1
  ip link set "$WLAN" up 2>/dev/null
  ip addr flush dev "$WLAN" 2>/dev/null
  ip addr add "$IP/24" dev "$WLAN" 2>/dev/null || return 1

  mkdir -p "$ROOT/ctrl"
  cat > "$ROOT/wpa.conf" <<EOF
ctrl_interface=$ROOT/ctrl
ap_scan=2
max_num_sta=8
network={
 ssid="$MAC_SSID"
 mode=2
 frequency=$_freq
 key_mgmt=WPA-PSK
 proto=RSN
 pairwise=CCMP
 group=CCMP
 ieee80211w=0
 psk="$MAC_PSK"
 ignore_broadcast_ssid=0
}
EOF
  chmod 600 "$ROOT/wpa.conf"
  : > "$ROOT/wpa.log"
  wpa_supplicant -t -Dnl80211 -i"$WLAN" -c"$ROOT/wpa.conf" >>"$ROOT/wpa.log" 2>&1 &
  echo $! > "$ROOT/wpa.pid"
  _n=0
  while [ "$_n" -lt 36 ]; do
    if grep -q AP-ENABLED "$ROOT/wpa.log" 2>/dev/null; then
      AP_BAND="$_bl"; AP_CH="$_ch"
      return 0
    fi
    kill -0 "$(cat "$ROOT/wpa.pid" 2>/dev/null)" 2>/dev/null || break
    sleep 0.25
    _n=$((_n + 1))
  done
  echo "mac-dev: ch $_ch ($_bl, $_ctry) rejected: $(tail -n 4 "$ROOT/wpa.log" 2>/dev/null | tr '\n' ' ')" >>"$L"
  kill "$(cat "$ROOT/wpa.pid" 2>/dev/null)" 2>/dev/null
  sleep 0.3
  return 1
}

dhcp_start() {
  # Omit 'opt router' and 'opt dns' intentionally so macOS:
  # 1) routes 10.10.0.0/24 directly on Wi-Fi without launching Captive Network Assistant popups,
  # 2) keeps internet working if an iPhone USB hotspot or Ethernet adapter is also connected!
  cat > "$ROOT/udhcpd.conf" <<EOF
start 10.10.0.10
end 10.10.0.90
interface $WLAN
lease_file $ROOT/leases
opt subnet 255.255.255.0
opt lease 3600
EOF
  : > "$ROOT/leases"
  ip -4 addr show "$WLAN" 2>/dev/null | grep -q "inet $IP/" || ip addr add "$IP/24" dev "$WLAN" 2>/dev/null
  if [ -x "$ROOT/busybox" ]; then
    "$ROOT/busybox" udhcpd -f "$ROOT/udhcpd.conf" >>"$ROOT/dhcp.log" 2>&1 &
  elif command -v udhcpd >/dev/null 2>&1; then
    udhcpd -f "$ROOT/udhcpd.conf" >>"$ROOT/dhcp.log" 2>&1 &
  else
    echo "mac-dev: no udhcpd binary found" >>"$L"
    return 1
  fi
  echo $! > "$ROOT/udhcpd.pid"
  sleep 0.25
  kill -0 "$(cat "$ROOT/udhcpd.pid" 2>/dev/null)" 2>/dev/null
}

count_clients() {
  _c=$(iw dev "$WLAN" station dump 2>/dev/null | grep -c '^Station ')
  echo "${_c:-0}"
}

start_guard() {
  (
    while [ -f "$ROOT/active" ]; do
      sleep 5
      [ -f "$ROOT/active" ] || exit 0
      # Keep wifi-connect away from wlan0
      if command -v systemctl >/dev/null 2>&1 && tmo 2 systemctl is-active wifi-connect.service >/dev/null 2>&1; then
        tmo 5 systemctl stop wifi-connect.service >/dev/null 2>&1
      fi
      # Re-ensure IP + DHCP + WebUI
      ip -4 addr show "$WLAN" 2>/dev/null | grep -q "inet $IP/" || ip addr add "$IP/24" dev "$WLAN" 2>/dev/null
      if ! kill -0 "$(cat "$ROOT/udhcpd.pid" 2>/dev/null)" 2>/dev/null; then
        dhcp_start
      fi
      _wp=$(cat /tmp/.ndg_web.pid 2>/dev/null)
      if [ -z "$_wp" ] || [ ! -d "/proc/$_wp" ]; then
        NDG_CODE="$NDG_CODE" USB_ROOT="$USB_ROOT" sh "$D/web-ui.sh" on >/dev/null 2>&1
      fi
      _cl=$(count_clients)
      _b=$(cat "$ROOT/band" 2>/dev/null); _ch=$(cat "$ROOT/channel" 2>/dev/null)
      if [ "${_cl:-0}" -ge 1 ] 2>/dev/null; then
        write_state "on" "${_b:-2.4GHz}" "${_ch:-6}" "1" "$_cl" "Mac verbunden (${_cl}) · http://10.10.0.1"
      else
        write_state "on" "${_b:-2.4GHz}" "${_ch:-6}" "1" "0" "Bereit fuer Mac · http://10.10.0.1"
      fi
    done
  ) </dev/null >/dev/null 2>&1 &
  echo $! > "$ROOT/guard.pid"
}

do_on() {
  lock
  if [ -f "$ROOT/active" ] && [ -f "$ROOT/wpa.pid" ] && kill -0 "$(cat "$ROOT/wpa.pid" 2>/dev/null)" 2>/dev/null; then
    NDG_CODE="$NDG_CODE" USB_ROOT="$USB_ROOT" L="$L" sh "$D/web-ui.sh" on
    fw_mac_open
    _cl=$(count_clients)
    write_state "on" "$(cat "$ROOT/band" 2>/dev/null)" "$(cat "$ROOT/channel" 2>/dev/null)" "1" "$_cl" "Bereit fuer Mac · http://10.10.0.1"
    return 0
  fi

  write_state "starting" "-" "-" "0" "0" "Trenne Android Auto..."
  mac_ap_down
  mkdir -p "$ROOT"
  : > "$ROOT/active"   # blocks wireless-start.sh while we bring the Mac AP up

  stop_projections

  # Ensure wlan0 exists
  if [ ! -d "/sys/class/net/$WLAN" ]; then
    grep -qi bcmdhd /proc/modules 2>/dev/null || modprobe bcmdhd 2>/dev/null
    _w=0; while [ ! -d "/sys/class/net/$WLAN" ] && [ "$_w" -lt 20 ]; do sleep 1; _w=$((_w + 1)); done
  fi
  if [ ! -d "/sys/class/net/$WLAN" ]; then
    rm -rf "$ROOT"
    write_state "off" "-" "-" "0" "0" "Fehler: kein wlan0 Wi-Fi Chip gefunden"
    return 1
  fi

  write_state "starting" "2.4GHz" "6" "0" "0" "Starte Mac-Hotspot ($MAC_SSID)..."
  tmo 6 systemctl stop supplicantmanager.path supplicantmanager.service >/dev/null 2>&1
  if command -v systemctl >/dev/null 2>&1 && tmo 2 systemctl is-active wifi-connect.service >/dev/null 2>&1; then
    tmo 6 systemctl stop wifi-connect.service >/dev/null 2>&1
  fi
  _k=$(pidof wpa_supplicant 2>/dev/null); [ -n "$_k" ] && kill -9 $_k 2>/dev/null
  _n=0; while [ -n "$(pidof wpa_supplicant 2>/dev/null)" ] && [ "$_n" -lt 8 ]; do sleep 0.25; _n=$((_n + 1)); done

  _bb=$(find_bb)
  if [ -n "$_bb" ]; then
    cp -f "$_bb" "$ROOT/busybox" 2>>"$L" && chmod 0755 "$ROOT/busybox" 2>>"$L"
  fi

  AP_BAND=""; AP_CH=""
  # Try 2.4 GHz Ch 6 first (100% compatible with every German/EU MacBook, zero 5 GHz UNII-3 issues), then fallbacks
  if try_ap_chan "2.4GHz" "6" "2437" "DE" "2g6/20" || \
     try_ap_chan "2.4GHz" "1" "2412" "DE" "2g1/20" || \
     try_ap_chan "5GHz" "36" "5180" "US" "5g36/20" || \
     try_ap_chan "5GHz" "149" "5745" "US" "5g149/20"; then
    :
  else
    mac_ap_down
    write_state "off" "-" "-" "0" "0" "Fehler: Hotspot konnte nicht gestartet werden"
    return 1
  fi

  command -v wl >/dev/null 2>&1 && tmo 3 wl -i "$WLAN" PM 0 >/dev/null 2>&1
  command -v iw >/dev/null 2>&1 && tmo 3 iw dev "$WLAN" set power_save off >/dev/null 2>&1

  if ! dhcp_start; then
    mac_ap_down
    write_state "off" "-" "-" "0" "0" "Fehler: DHCP-Server (udhcpd) fehlgeschlagen"
    return 1
  fi

  printf '%s\n' "$MAC_SSID" > "$ROOT/ssid"
  printf '%s\n' "$MAC_PSK" > "$ROOT/psk"
  printf '%s\n' "$AP_BAND" > "$ROOT/band"
  printf '%s\n' "$AP_CH" > "$ROOT/channel"
  : > "$ROOT/active"

  fw_mac_open
  NDG_CODE="$NDG_CODE" USB_ROOT="$USB_ROOT" L="$L" sh "$D/web-ui.sh" on
  start_guard

  write_state "on" "$AP_BAND" "$AP_CH" "1" "0" "Bereit fuer Mac · http://10.10.0.1"
  echo "mac-dev: ON ($MAC_SSID, $AP_BAND ch $AP_CH, ip $IP)" >>"$L"
  return 0
}

do_off() {
  lock
  write_state "stopping" "-" "-" "0" "0" "Beende Mac-Hotspot & starte Android Auto..."
  NDG_CODE="$NDG_CODE" USB_ROOT="$USB_ROOT" L="$L" sh "$D/web-ui.sh" off
  mac_ap_down

  # Hand wlan0 back cleanly; if AA_WIRELESS_AUTO=1, re-launch Wireless Android Auto in background
  _aa_auto=$(sed -n 's/^AA_WIRELESS_AUTO=\([01]\).*/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
  if [ "${_aa_auto:-1}" = "1" ] && [ -f "$NDG_MODS/android-auto/wireless-start.sh" ]; then
    _psk=$(tr -cd 'A-Za-z0-9' 2>/dev/null < "$USB_ROOT/.ndg_aa_psk" | head -c 32)
    ( PJ_PSK="$_psk" PJ_WAIT=86400 AA_WAIT_APP=30 sh "$NDG_MODS/android-auto/wireless-start.sh" ) >/dev/null 2>&1 </dev/null &
    write_state "off" "-" "-" "0" "0" "Aus · Wireless Android Auto startet wieder..."
    echo "mac-dev: OFF -> Wireless Android Auto relaunched" >>"$L"
  else
    ( tmo 3 connmanctl enable wifi >/dev/null 2>&1 ) &
    tmo 6 systemctl start supplicantmanager.path >/dev/null 2>&1
    write_state "off" "-" "-" "0" "0" "Aus"
    echo "mac-dev: OFF (AA_WIRELESS_AUTO=0)" >>"$L"
  fi
  return 0
}

case "${1:-status}" in
  on|start|1) do_on ;;
  off|stop|0) do_off ;;
  status)
    [ -f "$STATF" ] || write_state "off" "-" "-" "0" "0" "Aus (Android Auto Modus)"
    cat "$STATF"
    ;;
  *) echo "usage: $0 on|off|status"; exit 2 ;;
esac
