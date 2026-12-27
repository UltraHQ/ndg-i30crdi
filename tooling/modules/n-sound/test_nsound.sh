#!/bin/bash
# HOST tests for bin/ndg_nsound + the N Sound scripts. Offline: no audio device, no CAN. ./test_nsound.sh
HERE="$(cd "$(dirname "$0")" && pwd)"; B="$HERE/../../bin/ndg_nsound"; T=$(mktemp -d); P=0; F=0
ok(){ echo "  PASS  $*"; P=$((P+1)); }; ko(){ echo "  FAIL  $*"; F=$((F+1)); }
num(){ sed -n "s/.*$1 \([0-9.]*\).*/\1/p" "$2"; }
echo "== 1. profile library =="
n=$("$B" list | awk -F'\t' '$1 < 100' | wc -l); [ "$n" = 8 ] && ok "8 built-in profiles: $("$B" list | awk -F'\t' '$1 < 100 {print $2}' | tr '\n' ',' | sed 's/,$//')" || ko "profiles: $n"
echo "== 2. demo render per profile: loudness matched (v3 level: 50 % ~ twice the old 100 %), under the limiter ceiling, gearbox active =="
for i in 0 1 2 3 4 5 6 7; do
  NS_SETTINGS=/nonexistent NSOUND_POPS=1 "$B" render demo "$T/d$i.wav" $i 2> "$T/d$i.txt"
  rms=$(num rms "$T/d$i.txt"); pk=$(num peak "$T/d$i.txt"); sh=$(num shifts "$T/d$i.txt")
  awk -v r="$rms" -v p="$pk" 'BEGIN{exit !(r>0.24 && r<0.42 && p<0.96)}' && { [ "$i" = 7 ] || [ "${sh%.*}" -ge 6 ]; } \
    && ok "profile $i: rms $rms peak $pk shifts $sh" || ko "profile $i: rms $rms peak $pk shifts $sh"
done
[ "$(stat -c %s "$T/d0.wav")" = $((44 + 40*48000*4)) ] && ok "WAV size = 40 s stereo 16-bit 48 kHz" || ko "wav size $(stat -c %s "$T/d0.wav")"
echo "== 3. settings =="
NS_SETTINGS=/nonexistent NSOUND_VOL=0 "$B" render demo "$T/v0.wav" 0 2> "$T/v0.txt"; r=$(num rms "$T/v0.txt")
awk -v r="$r" 'BEGIN{exit !(r<0.0005)}' && ok "NSOUND_VOL=0 -> silent (rms $r)" || ko "vol 0 rms $r"
NS_SETTINGS=/nonexistent NSOUND_POPS=0 "$B" render demo "$T/p0.wav" 0 2> "$T/p0.txt"; n=$(num pops "$T/p0.txt")
[ "$n" = 0 ] && ok "NSOUND_POPS=0 -> no bangs" || ko "pops=0 gave $n"
NS_SETTINGS=/nonexistent NSOUND_POPS=2 "$B" render demo "$T/p2.wav" 0 2> "$T/p2.txt"; n2=$(num pops "$T/p2.txt"); n1=$(num pops "$T/d0.txt")
[ "${n2%.*}" -gt "${n1%.*}" ] && ok "NSOUND_POPS=2 (wild) $n2 bangs > mild $n1" || ko "wild $n2 mild $n1"
NS_SETTINGS=/nonexistent NSOUND_SHIFTS=0 "$B" render demo "$T/s0.wav" 0 2> "$T/s0.txt"; n=$(num shifts "$T/s0.txt")
[ "$n" = 0 ] && ok "NSOUND_SHIFTS=0 -> one long gear (0 shifts)" || ko "shifts=0 gave $n"
printf '# x\nNSOUND_PROFILE=1\nNSOUND_VOL=70\nOTHER=1\n' > "$T/set.conf"
NS_SETTINGS="$T/set.conf" "$B" render demo "$T/sp.wav" 2> "$T/sp.txt"; grep -q "profile 1 V8" "$T/sp.txt" && ok "settings file read (NSOUND_PROFILE=1 mid-file, not the default 3)" || ko "$(cat "$T/sp.txt")"
echo "== 4. real drive (g3, 395-465 s: held left paddle = regen 1-2-3-4 at 427.4 s) =="
NS_SETTINGS=/nonexistent NS_RENDER_LOG="$T/dr.log" "$B" render "$HERE/test/drive_g3_395_465.tsv" "$T/dr.wav" 0 2> "$T/dr.txt"
np=$(grep -c "paddle" "$T/dr.log"); grep -q "downshift 2 (paddle)" "$T/dr.log" && ok "paddle downshifts on the real regen steps ($(grep -o 'downshift [0-9] (paddle)' "$T/dr.log" | sort -u | tr '\n' ' '))" || ko "no paddle shifts: $(cat "$T/dr.txt")"
mx=$(awk '{if($3>m)m=$3}END{print m}' "$T/dr.log"); awk -v m="$mx" 'BEGIN{exit !(m<6900)}' && ok "rpm stays under the limiter on the real drive (max $mx)" || ko "max rpm $mx"
echo "== 5. live mode: feed, feed loss, speed cap, SIGTERM =="
FEED="$T/fast.json"; ST="$T/st.json"
feed(){ i=0; while [ -f "$T/feed.on" ]; do i=$((i+1)); printf '{"T":%d,"spd":%s,"lon":0.0,"p":{"ok":1,"kw":10,"mkw":%s,"rgl":3,"tq":%s,"ap":%s,"brk":0}}\n' $((1000+i*100)) "$1" "$2" "$3" "$4" > "$FEED.t"; mv "$FEED.t" "$FEED"; sleep 0.1; done; }
touch "$T/feed.on"; feed 60 30 60 70 & FP=$!
printf 'NSOUND_PROFILE=0\nNSOUND_VOL=60\nNSOUND_IDLE_S=0\n' > "$T/live.conf"
NS_FAST="$FEED" NS_STATUS="$ST" NS_SETTINGS="$T/live.conf" "$B" run > "$T/live.pcm" & SP=$!
# switched on at a steady 60 km/h: N Sound joins in the gear that speed would be in (not 1st), so any gear but 1st
sleep 2.5; s=$(cat "$ST"); echo "$s" | grep -q '"st":"run"' && echo "$s" | grep -q '"g":[2-8]' && ok "following the feed: $(echo "$s" | grep -o '"rpm":[0-9]*,"g":[0-9]*')" || ko "live: $s"
rm -f "$T/feed.on"; wait $FP 2>/dev/null; sleep 2.2; s=$(cat "$ST"); echo "$s" | grep -q '"st":"no-data"' && ok "feed stopped -> no-data (silent)" || ko "after feed loss: $s"
b0=$(stat -c %s "$T/live.pcm"); sleep 0.5; b1=$(stat -c %s "$T/live.pcm")
python3 -I - "$T/live.pcm" "$b0" <<'PY' && ok "PCM after feed loss is silent (max |x| < 30)" || ko "PCM not silent after feed loss"
import sys, struct
f=open(sys.argv[1],'rb'); f.seek(int(sys.argv[2])-48000); d=f.read(48000); x=struct.unpack('<%dh'%(len(d)//2), d)
sys.exit(0 if max(abs(v) for v in x) < 30 else 1)
PY
awk -v a="$b0" -v b="$b1" 'BEGIN{r=(b-a)/0.5/192000; exit !(r>0.6 && r<1.6)}' && ok "real-time paced (~1 s of audio per s)" || ko "pace $(( (b1-b0)*2 )) B/s"
kill -TERM $SP; wait $SP; rc=$?; [ $rc = 0 ] && grep -q '"st":"stopped"' "$ST" && ok "SIGTERM -> fade + exit 0, status stopped" || ko "rc $rc $(cat "$ST")"
touch "$T/feed.on"; feed 120 30 80 70 & FP=$!; printf 'NSOUND_VOL=60\nNSOUND_MAXKMH=100\n' > "$T/cap.conf"
NS_FAST="$FEED" NS_STATUS="$ST" NS_SETTINGS="$T/cap.conf" "$B" run > "$T/cap.pcm" & SP=$!; sleep 2.5; kill -TERM $SP; wait $SP; rm -f "$T/feed.on"; wait $FP 2>/dev/null
python3 -I - "$T/cap.pcm" <<'PY' && ok "NSOUND_MAXKMH=100 at 120 km/h -> silent" || ko "speed cap not silent"
import sys, struct
d=open(sys.argv[1],'rb').read()[192000:]; x=struct.unpack('<%dh'%(len(d)//2), d); sys.exit(0 if max(abs(v) for v in x) < 30 else 1)
PY
echo "== 5b. v2 (on-car feedback): wake triggers, instant picks, flywheel =="
feed2(){ i=0; while [ -f "$T/feed.on" ]; do i=$((i+1)); [ -f "$T/brk" ] && b=1 || b=0; [ -f "$T/roll" ] && v=6.0 || v=0.0; [ -f "$T/creep" ] && q=12 || q=0
  printf '{"T":%d,"spd":%s,"lon":0.0,"p":{"ok":1,"kw":0,"mkw":0,"rgl":3,"tq":%s,"ap":0,"brk":%d}}\n' $((1000+i*100)) "$v" "$q" "$b" > "$FEED.t"; mv "$FEED.t" "$FEED"; sleep 0.1; done; }
st(){ sed -n 's/.*"st":"\([a-z-]*\)".*/\1/p' "$ST"; }
CH="$T/choices"; mkdir -p "$CH"; printf 'NSOUND_IDLE_S=1\nNSOUND_PROFILE=0\n' > "$T/v2.conf"; rm -f "$T/brk" "$T/roll"
touch "$T/feed.on"; feed2 & FP=$!
NS_FAST="$FEED" NS_STATUS="$ST" NS_SETTINGS="$T/v2.conf" NS_CHOICES="$CH" "$B" run > /dev/null 2> "$T/v2.err" & SP=$!
sleep 3; [ "$(st)" = auto-stop ] && ok "standing still 1 s (NSOUND_IDLE_S=1) -> auto-stop" || ko "no auto-stop: $(cat "$ST")"
touch "$T/brk"; sleep 1; [ "$(st)" = run ] && grep -q "start (brake)" "$T/v2.err" && ok "brake press wakes the engine (logged: $(grep -o 'start (brake)' "$T/v2.err" | head -1))" || ko "brake wake: $(st) $(tail -2 "$T/v2.err")"
rm -f "$T/brk"; sleep 2.5; [ "$(st)" = auto-stop ] || ko "did not stop again"; touch "$T/roll"; sleep 1
[ "$(st)" = run ] && grep -q "start (moving)" "$T/v2.err" && ok "rolling (6 km/h, no pedal, no brake) wakes the engine" || ko "roll wake: $(st)"
sleep 1.2; for v in 0 3; do echo p > "$CH/NSOUND_PROFILE_$v"; done; sleep 1.1; cat "$CH/NSOUND_PROFILE_3" >/dev/null; sleep 1.2
grep -q '"pf":"I5 turbo"' "$ST" && ok "a hub pick (choice file newer than the settings) switches the engine within ~1 s" || ko "pick: $(grep -o '"pf":"[^"]*"' "$ST")"
rm -f "$T/roll"; sleep 2.5; [ "$(st)" = auto-stop ] || ko "did not stop (creep test)"; touch "$T/creep"; sleep 1
[ "$(st)" = run ] && grep -q "start (drive torque)" "$T/v2.err" && ok "creep torque in D (12 Nm at 0 km/h, brake released) wakes the engine" || ko "creep wake: $(st)"; rm -f "$T/creep"
grep -q "sum: .*| st " "$T/v2.err" && grep -q "^ndg_nsound run: profile" "$T/v2.err" && ok "diagnostics: header + 10 s summary lines on stderr (the stick log)" || ko "diag $(head -3 "$T/v2.err")"
kill -TERM $SP; wait $SP; rm -f "$T/feed.on"; wait $FP 2>/dev/null
for f in 1 2 3; do printf 'NSOUND_FLY=%s\n' $f > "$T/f.conf"; NS_SETTINGS="$T/f.conf" NS_RENDER_LOG="$T/f$f.log" "$B" render demo "$T/f.wav" 0 2>/dev/null
  eval r$f=$(awk '$1>=5.9 && $1<6.0 {print $3; exit}' "$T/f$f.log"); done
[ "$r1" -lt "$r2" ] && [ "$r2" -lt "$r3" ] && [ "$r1" -lt 1100 ] && ok "flywheel: 1.4 s after a rev light $r1 < medium $r2 < heavy $r3 rpm" || ko "flywheel $r1 $r2 $r3"
echo "== 5c. AppTestAgent: the audio overlay switch (mock D-Bus) =="
A="$HERE/../../bin/AppTestAgent"
o=$("$A" --dry-run set 0x01 1 2>&1); echo "$o" | grep -q 'ay=\[01 01\]' && ok "dry-run: connect Navi overlay = SetAudioMixingCHChange [01 01]" || ko "dry: $o"
for bad in "0x02 1" "0x41 1" "0x01 2" "0x00 0"; do "$A" --dry-run set $bad >/dev/null 2>&1; [ $? = 3 ] || ko "not refused: $bad"; done; ok "refuses other channels / values (rc 3): 0x02, 0x41, value 2, 0x00"
MB="$T/mb.sock"; ML="$T/mb.log"; python3 -I "$HERE/test/mockbus.py" "$MB" "$ML" & MP=$!; sleep 0.5
NDG_DBUS_SOCK="$MB" "$A" --log "$T/at.log" set 0x40 1 >/dev/null 2>&1; r1=$?
NDG_DBUS_SOCK="$MB" "$A" --log "$T/at.log" hold 0x01 2 >/dev/null 2>&1 & HP=$!; sleep 4.6; kill -TERM $HP; wait $HP; r2=$?
kill $MP 2>/dev/null; wait $MP 2>/dev/null
[ "$r1" = 0 ] && [ "$(sed -n 2p "$ML")" = "SetAudioMixingCHChange 4001" ] && ok "wire: Hello, then SetAudioMixingCHChange ay=40 01 (AA media mixing on)" || ko "set wire r=$r1 $(cat "$ML")"
n_on=$(grep -c "^SetAudioMixingCHChange 0101$" "$ML"); last=$(grep "SetAudioMixingCHChange" "$ML" | tail -1)
[ "$r2" = 0 ] && [ "$n_on" -ge 2 ] && [ "$last" = "SetAudioMixingCHChange 0100" ] && ok "hold 0x01 2: connect + $((n_on-1)) re-assert(s), SIGTERM -> disconnect [01 00] last" || ko "hold r=$r2 on=$n_on last=$last"
grep -q "SENT SetAudioMixingCHChange ay=\[01 00\]" "$T/at.log" && ok "every call logged (--log)" || ko "log $(tail -2 "$T/at.log")"
echo "== 6. scripts (fake aplay, fake stick, mock D-Bus; private /tmp via unshare) =="
S6="$HERE/test/.s6"; rm -rf "$S6"; mkdir -p "$S6"
unshare -rm sh -c "mount -t tmpfs ns6 /tmp && bash '$HERE/test/scripts_ns.sh' '$HERE' '$S6'" > "$S6.out" 2>&1
grep -E "^  (PASS|FAIL)" "$S6.out"; r=$(sed -n 's/^SCRIPTS //p' "$S6.out")
[ -n "$r" ] || { ko "section 6 did not run: $(tail -3 "$S6.out")"; r="0 1"; }
P=$((P + ${r% *})); F=$((F + ${r#* })); rm -rf "$S6" "$S6.out"
echo "== 7. v3: gear selector, start styles, crackle sensitivity =="
# trace: P standing (0-3 s), shift to D at 3 s, pull away 4-10 s, lift off 10-16 s, P again at 17 s
awk 'BEGIN{for(t=0;t<18000;t+=50){s=0;ap=0;tq=0;g=1
  if(t>=3000)g=0; if(t>=4000&&t<10000){s=(t-4000)/1000*7;ap=70;tq=90} if(t>=10000&&t<16000){s=42-(t-10000)/1000*4;tq=-40} if(t>=16000)s=0; if(t>=17000)g=1
  printf "%d\t%.1f\t%.1f\t0\t2\t%d\t0\t0\t%d\n",t,s,tq,ap,g}}' > "$T/g.tsv"
NS_SETTINGS=/nonexistent NS_RENDER_LOG="$T/g.log" "$B" render "$T/g.tsv" "$T/g.wav" 0 2>/dev/null
grep -q 'engaged D' "$T/g.log" && ok "P -> D: drivetrain clunk event (engaged D)" || ko "no 'engaged D' event"
grep -q 'park' "$T/g.log" && ok "D -> P: park event" || ko "no 'park' event"
NSOUND_PRND=0 NS_SETTINGS=/nonexistent NS_RENDER_LOG="$T/g0.log" "$B" render "$T/g.tsv" "$T/g0.wav" 0 2>/dev/null
grep -q 'engaged' "$T/g0.log" && ko "NSOUND_PRND=0 still reacts" || ok "NSOUND_PRND=0 ignores the gear selector"
for m in 0 1 2; do NSOUND_START=$m NS_SETTINGS=/nonexistent "$B" render demo "$T/s$m.wav" 0 2>/dev/null
  python3 -I - "$T/s$m.wav" > "$T/s$m.rms" <<'PY'
import sys, wave, struct, math
w = wave.open(sys.argv[1]); d = w.readframes(int(0.4 * 48000)); w.close()
x = struct.unpack('<%dh' % (len(d) // 2), d)[::2]; print('%.4f' % math.sqrt(sum(v * v for v in x) / len(x) / 32768.0 / 32768.0))
PY
done
awk -v a="$(cat "$T/s0.rms")" -v b="$(cat "$T/s2.rms")" 'BEGIN{exit !(a > b * 1.5)}' && ok "start: instant is up to level in the first 0.4 s ($(cat "$T/s0.rms")), starter is still cranking ($(cat "$T/s2.rms"))" || ko "start styles not distinct: instant $(cat "$T/s0.rms") starter $(cat "$T/s2.rms")"
n0=$(NSOUND_POPS=1 NSOUND_LIFT=0 NS_SETTINGS=/nonexistent "$B" render "$T/g.tsv" "$T/l0.wav" 0 2>&1 | sed -n 's/.*pops \([0-9]*\).*/\1/p')
n2=$(NSOUND_POPS=1 NSOUND_LIFT=2 NS_SETTINGS=/nonexistent "$B" render "$T/g.tsv" "$T/l2.wav" 0 2>&1 | sed -n 's/.*pops \([0-9]*\).*/\1/p')
[ "${n2:-0}" -gt "${n0:-0}" ] && ok "crackle sensitivity: any lift $n2 pops > hard lifts only $n0 (gentle 70/120 pedal drive)" || ko "LIFT has no effect: $n0 vs $n2"
# v3.1 (on-car: parked revving, 0 pops all session): blips in P must crackle on lift-off
awk 'BEGIN{for(t=0;t<12000;t+=50){ap=0;u=t%2000;if(t>1000&&u<600)ap=110;printf "%d\t0\t0\t0\t2\t%d\t0\t0\t1\n",t,ap}}' > "$T/rev.tsv"
r1=$(NSOUND_POPS=1 NS_SETTINGS=/nonexistent "$B" render "$T/rev.tsv" "$T/rv1.wav" 0 2>&1 | sed -n 's/.*pops \([0-9]*\).*/\1/p')
r3=$(NSOUND_POPS=3 NS_SETTINGS=/nonexistent "$B" render "$T/rev.tsv" "$T/rv3.wav" 0 2>&1 | sed -n 's/.*pops \([0-9]*\).*/\1/p')
[ "${r1:-0}" -ge 5 ] && [ "${r3:-0}" -gt $((r1 * 3)) ] && ok "parked rev blips crackle on lift-off: mild $r1, race $r3 pops" || ko "parked revs: mild $r1 race $r3 pops"
echo "== 7b. v3.5: brightness =="
NS_SETTINGS=/nonexistent NSOUND_VOL=75 "$B" render demo "$T/br.wav" 3 2>/dev/null; NS_SETTINGS=/nonexistent NSOUND_VOL=75 NSOUND_BRIGHT=0 "$B" render demo "$T/br0.wav" 3 2>/dev/null
cmp -s "$T/br.wav" "$T/br0.wav" && ok "brightness is off by default (NSOUND_BRIGHT=0 = no setting, bit for bit)" || ko "brightness default"
bp=$(NS_SETTINGS=/nonexistent NSOUND_VOL=75 NSOUND_BRIGHT=3 "$B" render demo "$T/br3.wav" 3 2>&1 | sed -n 's/.*peak \([0-9.]*\), rms \([0-9.]*\).*/\1 \2/p')
b0=$(NS_SETTINGS=/nonexistent NSOUND_VOL=75 NSOUND_BRIGHT=0 "$B" render demo "$T/br0.wav" 3 2>&1 | sed -n 's/.*peak \([0-9.]*\), rms \([0-9.]*\).*/\1 \2/p')
cmp -s "$T/br3.wav" "$T/br0.wav" && ko "brightness 3 changes nothing" || { echo "$b0 $bp" | awk '{exit !($3 < $1 + 0.03 && $4 > $2 * 0.8)}' && ok "brightness 3: same peak, level kept (peak rms: $b0 -> $bp)" || ko "brightness 3: $b0 -> $bp"; }
NS_SETTINGS=/nonexistent NSOUND_VOL=75 NSOUND_BRIGHT=0 "$B" render demo "$T/be0.wav" 7 2>/dev/null; NS_SETTINGS=/nonexistent NSOUND_VOL=75 NSOUND_BRIGHT=3 "$B" render demo "$T/be3.wav" 7 2>/dev/null
cmp -s "$T/be0.wav" "$T/be3.wav" && ok "Electric+ ignores brightness" || ko "Electric+ changes with brightness"
echo "== 8. v3.3: punch, headroom, cruise =="
r0=$(NS_SETTINGS=/nonexistent NSOUND_VOL=75 NSOUND_PUNCH=0 "$B" render demo "$T/u0.wav" 3 2>&1 | sed -n 's/.*rms \([0-9.]*\).*/\1/p')
r3=$(NS_SETTINGS=/nonexistent NSOUND_VOL=75 NSOUND_PUNCH=3 "$B" render demo "$T/u3.wav" 3 2>&1 | sed -n 's/.*rms \([0-9.]*\).*/\1/p')
awk -v a="$r0" -v b="$r3" 'BEGIN{exit !(b > a * 1.4)}' && ok "punch 3 is denser / louder at 75 % (the old 100 %): rms $r3 vs $r0 (punch 0)" || ko "punch: $r3 vs $r0"
for u in 0 2; do
  b1=$(NS_SETTINGS=/nonexistent NSOUND_VOL=75 NSOUND_PUNCH=$u "$B" render demo "$T/b75.wav" 0 2>&1 | sed -n 's/.*peak \([0-9.]*\), rms \([0-9.]*\).*/\1 \2/p')
  b2=$(NS_SETTINGS=/nonexistent NSOUND_VOL=100 NSOUND_PUNCH=$u "$B" render demo "$T/b100.wav" 0 2>&1 | sed -n 's/.*peak \([0-9.]*\), rms \([0-9.]*\).*/\1 \2/p')
  echo "$b1 $b2" | awk '{exit !($4 > $2 * 1.1 && $3 < $1 + 0.03)}' && ok "top of the range: 100 % is louder than 75 % (= the old 100 %) at the same peak, punch $u (peak rms: $b1 -> $b2)" || ko "top of the range, punch $u: $b1 -> $b2"
done
v9=$(NS_SETTINGS=/nonexistent NSOUND_VOL=150 "$B" render demo "$T/v150.wav" 0 2>&1 | sed -n 's/.*rms \([0-9.]*\).*/\1/p'); v1=$(NS_SETTINGS=/nonexistent NSOUND_VOL=100 "$B" render demo "$T/v100.wav" 0 2>&1 | sed -n 's/.*rms \([0-9.]*\).*/\1/p')
[ "$v9" = "$v1" ] && ok "NSOUND_VOL above 100 is clamped to 100" || ko "vol 150 rms $v9 vs 100 $v1"
NS_SETTINGS=/nonexistent NSOUND_VOL=100 NSOUND_PUNCH=0 "$B" render demo "$T/e0.wav" 7 2>/dev/null; NS_SETTINGS=/nonexistent NSOUND_VOL=100 NSOUND_PUNCH=4 "$B" render demo "$T/e4.wav" 7 2>/dev/null
cmp -s "$T/e0.wav" "$T/e4.wav" && ok "Electric+ ignores punch (punch 4 = punch 0, bit for bit)" || ko "Electric+ changes with punch"
p6=$(NS_SETTINGS=/nonexistent NSOUND_VOL=100 NSOUND_HEADROOM=6 "$B" render demo "$T/h6.wav" 3 2>&1 | sed -n 's/.*peak \([0-9.]*\).*/\1/p')
awk -v p="$p6" 'BEGIN{exit !(p < 0.50)}' && ok "NSOUND_HEADROOM=6 keeps the peak under -6 dBFS ($p6)" || ko "headroom 6: peak $p6"
awk 'BEGIN{print "# t_ms\tspd\ttq\tmkw\trgl\tap\tbrk\tlon"; for (i = 0; i < 40000; i += 50){ t = i / 1000
  if (t < 20){ s = 80; a = 22; q = 40 } else if (t < 24){ s = 80 + (t - 20) * 5; a = 70; q = 160 } else { s = 100; a = 25; q = 50 }
  print i "\t" s "\t" q "\t" q * s / 400 "\t1\t" a "\t0\t0" } }' > "$T/cr.tsv"
for c in 0 10; do NS_SETTINGS=/nonexistent NSOUND_CRUISE_S=$c NSOUND_CRUISE_PCT=50 NS_RENDER_LOG="$T/cr$c.log" "$B" render "$T/cr.tsv" "$T/cr$c.wav" 3 2>/dev/null; done
grep -q 'cruise: quieter' "$T/cr10.log" && ! grep -q 'cruise: quieter' "$T/cr0.log" && ok "cruise: quieter after 10 s steady (and never with NSOUND_CRUISE_S=0)" || ko "cruise event missing"
lv(){ python3 -c "import sys,wave,array,math
w=wave.open(sys.argv[1]);a=array.array('h',w.readframes(w.getnframes()))[0::2];v=a[int(sys.argv[2])*48000:int(sys.argv[3])*48000]
print(round(10*math.log10(sum(t*t for t in v)/len(v)/32768**2),1))" "$@"; }
if command -v python3 >/dev/null; then
  q0=$(lv "$T/cr0.wav" 16 20); q1=$(lv "$T/cr10.wav" 16 20); u0=$(lv "$T/cr0.wav" 20 24); u1=$(lv "$T/cr10.wav" 20 24)
  awk -v a="$q0" -v b="$q1" -v c="$u0" -v d="$u1" 'BEGIN{exit !(a - b > 3 && c - d < 1.5)}' \
    && ok "cruise: ${q0} -> ${q1} dB at a steady 80 km/h, back up when accelerating (${u0} vs ${u1})" || ko "cruise levels: steady $q0/$q1 accel $u0/$u1"
fi
echo "== 9. Firing Order engines (profiles 101+; untested feature): the loops recorded at build time (bin/ndg_nsound_fo.bin) =="
export NS_FO_LIVE=0                      # this section: the loops; section 10: the live simulation
FOB="$HERE/../../bin/ndg_nsound_fo.bin"
if [ ! -s "$FOB" ]; then echo "  SKIP  no bin/ndg_nsound_fo.bin (build_nsound.sh bakes it; needs g++ and curl)"; else
  ids=$(NS_FO="$FOB" "$B" list | awk -F'\t' '$1 > 100 {print $1}'); n=$(echo "$ids" | wc -w)
  want=$(sed -n 's/^key *= *NSOUND_PROFILE *| *[0-9]* *| *\([0-9,]*\) .*/\1/p' "$HERE/../MODULES.conf" | tr ',' '\n' | awk '$1 > 100' | sort -n | tr '\n' ' ')
  [ "$n" -ge 1 ] && [ "$(echo "$ids" | tr ' ' '\n' | sort -n | tr '\n' ' ')" = "$want" ] && ok "$n engines in the table = the NSOUND_PROFILE choices in MODULES.conf ($(echo $want))" || ko "table has: $(echo $ids) / MODULES.conf offers: $want"
  for i in $want; do grep -q "v: $i," "$HERE/../homescreen-pages/NdgNSound.qml" || ko "the page has no chip for engine $i"; done
  bad=""; for i in $ids; do
    NS_FO="$FOB" NS_SETTINGS=/nonexistent NSOUND_POPS=1 "$B" render demo "$T/fo.wav" $i 2> "$T/fo$i.txt"
    rms=$(num rms "$T/fo$i.txt"); pk=$(num peak "$T/fo$i.txt"); sh=$(num shifts "$T/fo$i.txt")
    grep -q "profile $i " "$T/fo$i.txt" && awk -v r="$rms" -v p="$pk" 'BEGIN{exit !(r>0.20 && r<0.50 && p<0.96)}' && [ "${sh%.*}" -ge 5 ] || bad="$bad $i(rms $rms peak $pk shifts $sh)"; done
  [ -z "$bad" ] && ok "demo render of each: its own engine plays, loudness in the built-in engines' range, under the limiter ceiling, gearbox active" || ko "demo:$bad"
  f=$(echo $ids | cut -d' ' -f1); name=$(NS_FO="$FOB" "$B" list | awk -F'\t' -v i="$f" '$1 == i {print $2}')
  NS_FO="$FOB" NS_SETTINGS=/nonexistent "$B" render demo "$T/fa.wav" $f 2>/dev/null; NS_FO="$FOB" NS_SETTINGS=/nonexistent "$B" render demo "$T/fb.wav" $f 2>/dev/null
  cmp -s "$T/fa.wav" "$T/fb.wav" && ok "renders are reproducible" || ko "two renders of engine $f differ"
  NS_FO="$FOB" NS_SETTINGS=/nonexistent NSOUND_POPS=2 "$B" render demo "$T/fp.wav" $f 2> "$T/fp.txt"; np=$(num pops "$T/fp.txt")
  [ "${np%.*}" -gt 20 ] && [ "${np%.*}" -lt 1500 ] && ok "overrun crackle fires for them too ($np bangs in the demo, wild)" || ko "pops $np"
  # the loops cost about what a built-in engine does
  t0=$(date +%s%N); NS_FO="$FOB" NS_SETTINGS=/nonexistent "$B" render demo "$T/fa.wav" $f 2>/dev/null; t1=$(date +%s%N); NS_SETTINGS=/nonexistent "$B" render demo "$T/fb.wav" 3 2>/dev/null; t2=$(date +%s%N)
  [ $(( (t1-t0) )) -lt $(( 3*(t2-t1) + 500000000 )) ] && ok "CPU: 40 s of engine $f rendered in $(( (t1-t0)/1000000 )) ms (built-in I5: $(( (t2-t1)/1000000 )) ms)" || ko "slow: $(( (t1-t0)/1000000 )) ms vs $(( (t2-t1)/1000000 )) ms"
  # the gate: untested, so only with the Untested features switch; without it (or without the table) the I5 turbo plays
  NS_FO="$FOB" NS_SETTINGS=/nonexistent TRY_UNTESTED=0 "$B" render demo "$T/fg.wav" $f 2> "$T/fg.txt"
  grep -q "not played: Firing Order engines are untested" "$T/fg.txt" && grep -q "profile 3 I5 turbo" "$T/fg.txt" && ok "Untested features off -> not played, the I5 turbo plays instead" || ko "gate: $(cat "$T/fg.txt")"
  NS_FO=/nonexistent/fo.bin NS_SETTINGS=/nonexistent "$B" render demo "$T/fg.wav" $f 2> "$T/fg.txt"; rc=$?
  [ $rc = 0 ] && grep -q "no engine table file" "$T/fg.txt" && grep -q "profile 3 I5 turbo" "$T/fg.txt" && ok "no table file -> the I5 turbo plays, no crash" || ko "no table: rc $rc $(cat "$T/fg.txt")"
  head -c 300000 "$FOB" > "$T/cut.bin"; NS_FO="$T/cut.bin" NS_SETTINGS=/nonexistent "$B" render demo "$T/fg.wav" $f 2> "$T/fg.txt"; rc=$?
  [ $rc = 0 ] && grep -q "table not readable" "$T/fg.txt" && grep -q "profile 3 I5 turbo" "$T/fg.txt" && ok "cut-off table file -> refused, the I5 turbo plays" || ko "cut table: rc $rc $(cat "$T/fg.txt")"
  { head -c 80 "$FOB"; head -c 20000 /dev/urandom; tail -c +20081 "$FOB"; } > "$T/junk.bin"; rc=0
  for i in $ids; do NS_FO="$T/junk.bin" NS_SETTINGS=/nonexistent "$B" render demo "$T/fg.wav" $i 2>/dev/null || rc=$?; done
  [ $rc = 0 ] && ok "table with a scrambled engine list -> every pick still renders (bounds checked, no crash)" || ko "scrambled table: rc $rc"
  # live: a pick on the hub switches to it, and switching Untested features off switches back
  touch "$T/feed.on"; feed 60 30 60 70 & FP=$!; CH9="$T/ch9"; mkdir -p "$CH9"
  printf 'NSOUND_PROFILE=0\nNSOUND_IDLE_S=0\nTRY_UNTESTED=1\n' > "$T/fo.conf"
  NS_FO="$FOB" NS_FAST="$FEED" NS_STATUS="$ST" NS_SETTINGS="$T/fo.conf" NS_CHOICES="$CH9" "$B" run > "$T/fo.pcm" 2> "$T/fo.err" & SP=$!
  sleep 2.2; echo p > "$CH9/NSOUND_PROFILE_$f"; cat "$CH9/NSOUND_PROFILE_$f" > /dev/null; sleep 1.5
  grep -q "\"pf\":\"$name\"" "$ST" && grep -q "\"pi\":$f," "$ST" && ok "live: a hub pick switches to $name ($(grep -o '"rpm":[0-9]*,"g":[0-9]*' "$ST"))" || ko "live pick: $(cat "$ST")"
  b0=$(stat -c %s "$T/fo.pcm"); sleep 1; b1=$(stat -c %s "$T/fo.pcm")
  python3 -I - "$T/fo.pcm" "$b0" <<'PY' && ok "live: it is audible and under full scale" || ko "live PCM silent or clipped"
import sys, struct
f=open(sys.argv[1],'rb'); f.seek(int(sys.argv[2])-96000); d=f.read(96000); x=struct.unpack('<%dh'%(len(d)//2), d); m=max(abs(v) for v in x)
sys.exit(0 if 1500 < m < 32700 else 1)
PY
  awk -v a="$b0" -v b="$b1" 'BEGIN{r=(b-a)/192000; exit !(r>0.6 && r<1.6)}' && ok "live: real-time paced" || ko "pace $((b1-b0)) B/s"
  sleep 1.1; printf 'NSOUND_PROFILE=%s\nNSOUND_IDLE_S=0\nTRY_UNTESTED=0\n' "$f" > "$T/fo.conf"; sleep 1.5
  grep -q '"pf":"I5 turbo"' "$ST" && grep -q "not played: Firing Order engines are untested" "$T/fo.err" && ok "live: Untested features switched off -> back to the I5 turbo, reason in the log" || ko "live gate: $(cat "$ST") $(tail -2 "$T/fo.err")"
  kill -TERM $SP; wait $SP; rm -f "$T/feed.on"; wait $FP 2>/dev/null
fi
unset NS_FO_LIVE
echo "== 10. Firing Order engines simulated live (ndg_fo_live.cpp: Firing Order itself at 32 / 24 kHz inside ndg_nsound) =="
if [ ! -s "$FOB" ] || ! "$B" live > /dev/null; then echo "  SKIP  this ndg_nsound has no live simulation (build_nsound.sh adds it; needs g++ and curl)"; else
  ids=$(NS_FO="$FOB" "$B" list | awk -F'\t' '$1 > 100 {print $1}'); f=$(echo $ids | cut -d' ' -f1)
  for r in 32 24; do bad=""; for i in $ids; do
      NS_FO="$FOB" NS_FO_LIVE=0 NS_SETTINGS=/nonexistent NSOUND_POPS=1 "$B" render demo "$T/fl.wav" $i 2> "$T/fl0.txt"; r0=$(num rms "$T/fl0.txt")
      NS_FO="$FOB" NS_FO_LIVE=$r NS_SETTINGS=/nonexistent NSOUND_POPS=1 "$B" render demo "$T/fl.wav" $i 2> "$T/fl.txt"
      rms=$(num rms "$T/fl.txt"); pk=$(num peak "$T/fl.txt"); sh=$(num shifts "$T/fl.txt")
      grep -q "simulated at $r kHz" "$T/fl.txt" && ! grep -q "went wrong" "$T/fl.txt" && [ "${sh%.*}" -ge 5 ] \
        && awk -v r="$rms" -v p="$pk" -v l="$r0" 'BEGIN{exit !(r>0.20 && r<0.50 && p<0.96 && r/l>0.75 && r/l<1.35)}' || bad="$bad $i(rms $rms loops $r0 peak $pk shifts $sh)"; done
    [ -z "$bad" ] && ok "$r kHz, demo render of each: the simulation runs and stays sane, as loud as its loops (within 2.5 dB), gearbox active" || ko "$r kHz:$bad"; done
  NS_FO="$FOB" NS_SETTINGS=/nonexistent "$B" render demo "$T/fa.wav" $f 2> "$T/fl.txt"; NS_FO="$FOB" NS_SETTINGS=/nonexistent "$B" render demo "$T/fb.wav" $f 2>/dev/null
  grep -q "simulated at 32 kHz" "$T/fl.txt" && cmp -s "$T/fa.wav" "$T/fb.wav" && ok "live is the default, at 32 kHz; renders are reproducible" || ko "default / reproducible: $(cat "$T/fl.txt")"
  NS_FO="$FOB" NS_FO_LIVE=0 NS_SETTINGS=/nonexistent "$B" render demo "$T/fb.wav" $f 2> "$T/fl.txt"
  ! grep -q "simulated" "$T/fl.txt" && ! cmp -s "$T/fa.wav" "$T/fb.wav" && ok "NS_FO_LIVE=0 -> the loops" || ko "loops: $(cat "$T/fl.txt")"
  printf 'NSOUND_FO_LIVE=0\n' > "$T/fl.conf"; NS_FO="$FOB" NS_SETTINGS="$T/fl.conf" "$B" render demo "$T/fc.wav" $f 2> "$T/fl.txt"
  ! grep -q "simulated" "$T/fl.txt" && cmp -s "$T/fb.wav" "$T/fc.wav" && ok "NSOUND_FO_LIVE=0 in the settings -> the loops" || ko "setting: $(cat "$T/fl.txt")"
  # cost on this host, heaviest engine (the head unit is several times slower: the watchdog below is what protects it)
  h=$(echo "$ids" | tr ' ' '\n' | grep -x 125 || echo $f)
  t0=$(date +%s%N); NS_FO="$FOB" NS_SETTINGS=/nonexistent "$B" render demo "$T/fa.wav" $h 2>/dev/null; t1=$(date +%s%N)
  [ $(( (t1-t0)/1000000 )) -lt 12000 ] && ok "CPU: 40 s of engine $h simulated at 32 kHz in $(( (t1-t0)/1000000 )) ms on this host" || ko "slow: $(( (t1-t0)/1000000 )) ms"
  # real time: status says live; switching it off and on from the hub; the watchdog steps down when it is too heavy
  touch "$T/feed.on"; feed 60 30 60 70 & FP=$!; CH10="$T/ch10"; mkdir -p "$CH10"
  printf 'NSOUND_PROFILE=%s\nNSOUND_IDLE_S=0\nTRY_UNTESTED=1\n' "$f" > "$T/fl.conf"
  NS_FO="$FOB" NS_FAST="$FEED" NS_STATUS="$ST" NS_SETTINGS="$T/fl.conf" NS_CHOICES="$CH10" "$B" run > "$T/fl.pcm" 2> "$T/fl.err" & SP=$!
  sleep 2.5; grep -q '"fo":1,"live":32,' "$ST" && ok "run: simulated live at 32 kHz ($(grep -o '"cpu":[0-9]*' "$ST") % of a core on this host)" || ko "run live: $(cat "$ST")"
  b0=$(stat -c %s "$T/fl.pcm"); sleep 1; b1=$(stat -c %s "$T/fl.pcm")
  python3 -I - "$T/fl.pcm" "$b0" <<'PY' && ok "run: it is audible and under full scale" || ko "live PCM silent or clipped"
import sys, struct
f=open(sys.argv[1],'rb'); f.seek(int(sys.argv[2])-96000); d=f.read(96000); x=struct.unpack('<%dh'%(len(d)//2), d); m=max(abs(v) for v in x)
sys.exit(0 if 1500 < m < 32700 else 1)
PY
  awk -v a="$b0" -v b="$b1" 'BEGIN{r=(b-a)/192000; exit !(r>0.6 && r<1.6)}' && ok "run: real-time paced" || ko "pace $((b1-b0)) B/s"
  sleep 1.1; echo p > "$CH10/NSOUND_FO_LIVE_0"; cat "$CH10/NSOUND_FO_LIVE_0" > /dev/null; sleep 1.2
  grep -q '"fo":1,"live":0,' "$ST" && ok "run: Live simulation switched off on the hub -> the loops, same engine" || ko "live off: $(cat "$ST")"
  sleep 1.1; echo p > "$CH10/NSOUND_FO_LIVE_1"; cat "$CH10/NSOUND_FO_LIVE_1" > /dev/null; sleep 1.2
  grep -q '"fo":1,"live":32,' "$ST" && ok "run: switched on again -> simulated" || ko "live on: $(cat "$ST")"
  kill -TERM $SP; wait $SP
  NS_FO_CPU=1 NS_FO="$FOB" NS_FAST="$FEED" NS_STATUS="$ST" NS_SETTINGS="$T/fl.conf" NS_CHOICES="$T/none" "$B" run > "$T/fl.pcm" 2> "$T/fl.err" & SP=$!
  sleep 5.5; grep -q "down to 24 kHz" "$T/fl.err" && grep -q '"live":24,' "$ST" && ok "watchdog: too heavy at 32 kHz for 3 s -> 24 kHz" || ko "watchdog 1: $(grep -i live "$T/fl.err") $(cat "$ST")"
  sleep 3.5; grep -q "the recorded loops play" "$T/fl.err" && grep -q '"fo":1,"live":0,' "$ST" && ok "watchdog: still too heavy at 24 kHz -> the recorded loops, same engine" || ko "watchdog 2: $(grep -i live "$T/fl.err") $(cat "$ST")"
  b0=$(stat -c %s "$T/fl.pcm"); sleep 1; b1=$(stat -c %s "$T/fl.pcm")
  awk -v a="$b0" -v b="$b1" 'BEGIN{r=(b-a)/192000; exit !(r>0.6 && r<1.6)}' && ok "watchdog: sound carries on in real time" || ko "pace after step-down $((b1-b0)) B/s"
  kill -TERM $SP; wait $SP
  # a busy head unit: the simulation is under the limit but does not get its time, and the sound falls behind
  NS_TEST_SLOW_US=7000 NS_FO="$FOB" NS_FAST="$FEED" NS_STATUS="$ST" NS_SETTINGS="$T/fl.conf" NS_CHOICES="$T/none" "$B" run > "$T/fl.pcm" 2> "$T/fl.err" & SP=$!
  sleep 10; grep -q "falling behind" "$T/fl.err" && grep -q '"fo":1,"live":0,' "$ST" && ok "watchdog: sound falling behind the clock -> steps down to the loops ($(grep -c 'falling behind' "$T/fl.err") steps)" || ko "watchdog lag: $(grep -i live "$T/fl.err") $(cat "$ST")"
  b0=$(stat -c %s "$T/fl.pcm"); sleep 1; b1=$(stat -c %s "$T/fl.pcm")
  awk -v a="$b0" -v b="$b1" 'BEGIN{r=(b-a)/192000; exit !(r>0.6 && r<4)}' && ok "watchdog: and the sound is back on the clock" || ko "pace after lag step-down $((b1-b0)) B/s"
  kill -TERM $SP; wait $SP
  # time lost before (a stall at start, as on the car) is not "falling behind": a reader at real-time speed, 2 s already lost
  mkfifo "$T/ff"; python3 -I -c 'import sys,time
f=open(sys.argv[1],"rb",buffering=0); t=time.time(); n=0
while True:
    b=f.read(3840)
    if not b: break
    n+=len(b); d=n/192000-(time.time()-t)
    if d>0: time.sleep(d)' "$T/ff" & RP=$!
  NS_TEST_LAG_S=2 NS_FO="$FOB" NS_FAST="$FEED" NS_STATUS="$ST" NS_SETTINGS="$T/fl.conf" NS_CHOICES="$T/none" "$B" run > "$T/ff" 2> "$T/fl.err" & SP=$!
  sleep 8; grep -q '"fo":1,"live":32,' "$ST" && ! grep -q "falling behind\|down to 24" "$T/fl.err" && ok "watchdog: 2 s lost earlier, simulation keeping up now -> stays live" || ko "watchdog standing lag: $(grep -i live "$T/fl.err") $(cat "$ST")"
  kill -TERM $SP; wait $SP; wait $RP 2>/dev/null; rm -f "$T/feed.on"; wait $FP 2>/dev/null
fi
rm -rf "$T"; echo "== $P passed, $F failed =="; [ $F = 0 ]
