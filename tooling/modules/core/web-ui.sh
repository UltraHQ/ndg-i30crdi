#!/bin/sh
# RAM-only Mobile WebUI daemon (ndg_web) for Wireless Android Auto Wi-Fi (http://10.10.0.1:8080).
# Opens iptables port 8080 & 80 ONLY on wlan0 for the local Wireless AA subnet (10.10.0.0/24).
L="${L:-/dev/null}"
PIDF=/tmp/.ndg_web.pid
PORT=8080
WLAN=wlan0

find_bin() {
  for _b in "${NDG_CODE:-}/bin/ndg_web" /tmp/.ndg_rt/bin/ndg_web "${USB_ROOT:-}/bin/ndg_web" /tmp/.ndg_code/bin/ndg_web; do
    [ -x "$_b" ] && { echo "$_b"; return 0; }
  done
  return 1
}

fw_open() {
  command -v iptables >/dev/null 2>&1 || return 0
  # Match wireless.sh's exact proven INPUT rule style (no -d filter so it works before/after IP assign)
  iptables -C INPUT -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || \
    iptables -I INPUT 1 -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || true
  iptables -C INPUT -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 80 -j ACCEPT 2>/dev/null || \
    iptables -I INPUT 1 -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 80 -j ACCEPT 2>/dev/null || true
  # Optional port 80 -> 8080 redirect so http://10.10.0.1 works without typing :8080
  iptables -t nat -C PREROUTING -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 80 -j REDIRECT --to-port "$PORT" 2>/dev/null || \
    iptables -t nat -I PREROUTING 1 -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 80 -j REDIRECT --to-port "$PORT" 2>/dev/null || true
}

fw_close() {
  command -v iptables >/dev/null 2>&1 || return 0
  while iptables -D INPUT -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null; do :; done
  while iptables -D INPUT -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 80 -j ACCEPT 2>/dev/null; do :; done
  while iptables -D INPUT -i "$WLAN" -s 10.10.0.0/24 -d 10.10.0.1 -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null; do :; done
  while iptables -D INPUT -i "$WLAN" -s 10.10.0.0/24 -d 10.10.0.1 -p tcp --dport 80 -j ACCEPT 2>/dev/null; do :; done
  while iptables -t nat -D PREROUTING -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 80 -j REDIRECT --to-port "$PORT" 2>/dev/null; do :; done
  while iptables -t nat -D PREROUTING -i "$WLAN" -s 10.10.0.0/24 -d 10.10.0.1 -p tcp --dport 80 -j REDIRECT --to-port "$PORT" 2>/dev/null; do :; done
}

do_on() {
  fw_open
  if [ -f "$PIDF" ]; then
    _p=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$_p" ] && [ -d "/proc/$_p" ]; then
      echo "web-ui: already running (pid $_p) + firewall ensured on http://10.10.0.1:$PORT" >>"$L"
      return 0
    fi
  fi
  _bin=$(find_bin) || { echo "web-ui: ndg_web binary not found" >>"$L"; return 1; }
  cp -f "$_bin" /tmp/.ndg_web_bin 2>/dev/null && chmod 0755 /tmp/.ndg_web_bin
  /tmp/.ndg_web_bin "$PORT" >/dev/null 2>&1 </dev/null &
  echo $! > "$PIDF"
  echo "web-ui: ON (pid $!) -> http://10.10.0.1:$PORT (Wireless AA Wi-Fi)" >>"$L"
}

do_off() {
  if [ -f "$PIDF" ]; then
    _p=$(cat "$PIDF" 2>/dev/null)
    [ -n "$_p" ] && kill "$_p" 2>/dev/null
    rm -f "$PIDF"
  fi
  for _p in $(pidof .ndg_web_bin ndg_web 2>/dev/null); do kill "$_p" 2>/dev/null; done
  fw_close
  echo "web-ui: OFF" >>"$L"
}

case "${1:-apply}" in
  on|1|start) do_on ;;
  off|0|stop) do_off ;;
  *)
    _v=$(sed -n 's/^WEB_UI=\([01]\)$/\1/p' /tmp/.ndg_settings.conf 2>/dev/null | tail -n 1)
    if [ "${_v:-1}" = "1" ]; then do_on; else do_off; fi
    ;;
esac
