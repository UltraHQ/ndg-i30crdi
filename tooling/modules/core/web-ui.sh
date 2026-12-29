#!/bin/sh
# RAM-only Mobile WebUI daemon (ndg_web) for Wireless Android Auto Wi-Fi (http://10.10.0.1:8080).
# Opens iptables port 8080 & 80 ONLY on wlan0 for the local Wireless AA subnet (10.10.0.0/24).
L="${L:-/dev/null}"
PIDF=/tmp/.ndg_web.pid
STATF=/tmp/.ndg_web_status
PORT=8080
WLAN=wlan0

find_bin() {
  # Use -s (not -x!): files unzipped on Windows/Android onto FAT32 lose the +x bit until chmod in /tmp.
  for _b in "${NDG_CODE:-}/bin/ndg_web" /tmp/.ndg_rt/bin/ndg_web "${USB_ROOT:-}/bin/ndg_web" /tmp/.ndg_code/bin/ndg_web; do
    [ -s "$_b" ] && { echo "$_b"; return 0; }
  done
  return 1
}

fw_open() {
  command -v iptables >/dev/null 2>&1 || return 0
  iptables -C INPUT -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || \
    iptables -I INPUT 1 -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || true
  iptables -C INPUT -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 80 -j ACCEPT 2>/dev/null || \
    iptables -I INPUT 1 -i "$WLAN" -s 10.10.0.0/24 -p tcp --dport 80 -j ACCEPT 2>/dev/null || true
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

write_status() {
  _p=$(cat "$PIDF" 2>/dev/null)
  _alive=0; [ -n "$_p" ] && [ -d "/proc/$_p" ] && _alive=1
  _lst=0; grep -qi ':1F90 ' /proc/net/tcp 2>/dev/null && _lst=1
  _fw=0; iptables -S INPUT 2>/dev/null | grep -q -- '--dport 8080 -j ACCEPT' && _fw=1
  printf 'alive=%s pid=%s listen=%s fw=%s\n' "$_alive" "${_p:-0}" "$_lst" "$_fw" > "$STATF"
}

do_on() {
  fw_open
  if [ -f "$PIDF" ]; then
    _p=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$_p" ] && [ -d "/proc/$_p" ]; then
      write_status
      echo "web-ui: already running (pid $_p) + firewall ensured on http://10.10.0.1:$PORT" >>"$L"
      return 0
    fi
  fi
  _bin=$(find_bin) || {
    printf 'alive=0 pid=0 listen=0 fw=0 err=no_bin\n' > "$STATF"
    echo "web-ui: ndg_web binary not found" >>"$L"
    return 1
  }
  cp -f "$_bin" /tmp/.ndg_web_bin 2>>"$L" && chmod 0755 /tmp/.ndg_web_bin 2>>"$L"
  /tmp/.ndg_web_bin "$PORT" >/tmp/.ndg_web.err 2>&1 </dev/null &
  echo $! > "$PIDF"
  sleep 1
  write_status
  echo "web-ui: ON (pid $(cat "$PIDF" 2>/dev/null), $(cat "$STATF" 2>/dev/null)) -> http://10.10.0.1:$PORT" >>"$L"
}

do_off() {
  if [ -f "$PIDF" ]; then
    _p=$(cat "$PIDF" 2>/dev/null)
    [ -n "$_p" ] && kill "$_p" 2>/dev/null
    rm -f "$PIDF"
  fi
  for _p in $(pidof .ndg_web_bin ndg_web 2>/dev/null); do kill "$_p" 2>/dev/null; done
  fw_close
  printf 'alive=0 pid=0 listen=0 fw=0\n' > "$STATF"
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
