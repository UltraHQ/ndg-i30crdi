#!/bin/sh
# Host test: android-auto/_aa_pid.sh aa_shim_preload_wait (the shared CarPlay shim loads an Android Auto helper itself;
# the arm scripts must wait for it instead of injecting a second copy). Fake /proc + a stubbed pidof; nothing on the host
# is touched outside a temp dir. Run: sh tooling/modules/android-auto/test/shim_preload_wait_test.sh
HERE=$(cd "$(dirname "$0")" && pwd); MOD=$(cd "$HERE/.." && pwd)
T=$(mktemp -d /tmp/ndg_preload_test.XXXXXX); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/proc/4242" "$T/bin" "$T/fw" "$T/run"
printf '#!/bin/sh\n[ "$1" = AppProjection ] && cat %s/pid 2>/dev/null\n' "$T" > "$T/bin/pidof"; chmod 755 "$T/bin/pidof"
echo 4242 > "$T/pid"
PATH="$T/bin:$PATH"; export PATH
AA_PROC="$T/proc"; AA_CPFW="$T/fw"; AA_CPRUN="$T/run"
. "$MOD/_aa_pid.sh"
pass=0; fail=0
ok(){ if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1 (got $2, want $3)"; fi; }
SHIM=/run/.ndg_cp_fw/libCarPlayAppFramework.real.so

# 1 not listed -> 1 at once (inject as before)
: > "$T/fw/also.list"; : > "$T/proc/4242/maps"
aa_shim_preload_wait ev_aa_model.so 3; ok "not listed -> inject" $? 1
# 2 listed but the shim is not in AppProjection -> 1 at once
echo "/run/.ndg_cp_fw/ev_aa_model.so" > "$T/fw/also.list"
s=$(date +%s); aa_shim_preload_wait ev_aa_model.so 3; r=$?; ok "listed, no shim -> inject" $r 1; ok "  ... without waiting" $(( $(date +%s) - s < 2 )) 1
# 3 listed + shim + already mapped -> 0
printf '7f00 r-xp 0 0 0 %s\n7f01 r-xp 0 0 0 /run/.ndg_cp_fw/ev_aa_model.so\n' "$SHIM" > "$T/proc/4242/maps"
aa_shim_preload_wait ev_aa_model.so 3; ok "mapped by the shim -> re-arm" $? 0
# 4 listed + shim, done for THIS pid but not mapped (dlopen failed) -> 1 at once
printf '7f00 r-xp 0 0 0 %s\n' "$SHIM" > "$T/proc/4242/maps"; echo "4242 0" > "$T/run/also.done"
aa_shim_preload_wait ev_aa_model.so 3; ok "shim done, not loaded -> inject" $? 1
# 5 a done marker from an older pid does not count: waits to the limit, then 1
echo "1111 1" > "$T/run/also.done"
s=$(date +%s); aa_shim_preload_wait ev_aa_model.so 2; r=$?; ok "stale done -> waits, then inject" $r 1; ok "  ... waited the limit" $(( $(date +%s) - s >= 2 )) 1
# 6 the helper appears while waiting -> 0
rm -f "$T/run/also.done"
( sleep 1; printf '7f00 r-xp 0 0 0 %s\n7f01 r-xp 0 0 0 /run/.ndg_cp_fw/aa_nav.so\n' "$SHIM" > "$T/proc/4242/maps" ) &
echo "/run/.ndg_cp_fw/aa_nav.so" > "$T/fw/also.list"
aa_shim_preload_wait aa_nav.so 5; ok "appears while waiting -> re-arm" $? 0; wait
# 7 a name that is only a suffix of a listed one is not listed
echo "/run/.ndg_cp_fw/xaa_nav.so" > "$T/fw/also.list"
aa_shim_preload_wait aa_nav.so 2; ok "suffix match refused" $? 1
# 8 AA_FAST_MIN_UP (25 s): a pid another start script confirmed is trusted at once from there, watched again before, and
#   never trusted when it is another process
mkstat(){ echo "4242 (AppProjection) S 1 1 1 0 -1 0 0 0 0 0 0 0 0 0 20 0 9 0 $1 0 0" > "$T/proc/4242/stat"; }
AA_STABLE_CACHE="$T/stable"; AA_FAST_START=1; printf 'TracerPid:\t0\n' > "$T/proc/4242/status"; mkstat 900; echo "4242 900" > "$T/stable.AppProjection"
ok "default threshold" "$AA_FAST_MIN_UP" 25
echo "30.00 1" > "$T/proc/uptime"; : > "$T/log"; aa_stable_pid AppProjection 2 5 "$T/log" >/dev/null; ok "uptime 30 s, confirmed -> trusted" "$(grep -c 'already confirmed' "$T/log")" 1
echo "20.00 1" > "$T/proc/uptime"; : > "$T/log"; aa_stable_pid AppProjection 2 5 "$T/log" >/dev/null; ok "uptime 20 s -> watched again" "$(grep -c 'waited 2s' "$T/log")" 1
echo "30.00 1" > "$T/proc/uptime"; mkstat 1500; : > "$T/log"; aa_stable_pid AppProjection 2 5 "$T/log" >/dev/null; ok "same pid, other process -> watched again" "$(grep -c 'waited 2s' "$T/log")" 1
# 9 confirmed by another script while this one is watching -> returns then, not after its own full watch
echo "30.00 1" > "$T/proc/uptime"; mkstat 900; rm -f "$T/stable.AppProjection"; ( sleep 1; echo "4242 900" > "$T/stable.AppProjection" ) &
s=$(date +%s); : > "$T/log"; aa_stable_pid AppProjection 8 20 "$T/log" >/dev/null; ok "confirmed meanwhile -> stops watching" $(( $(date +%s) - s < 5 )) 1; wait
echo "preload wait: $pass passed, $fail failed"; [ "$fail" = 0 ]
