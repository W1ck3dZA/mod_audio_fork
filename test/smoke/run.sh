#!/bin/sh
# Smoke test: mod_audio_fork in the FreeSWITCH it was built for, on a real SIP call, streaming to a websocket.
# FreeSWITCH calls itself (internal -> external profile) and bridges that leg to a second self-call; both far
# ends play a 440 Hz tone, so both directions carry audio, as on a live proxied call. The test forks leg A in
# stereo at 16 kHz with JSON metadata, the form the design pack uses, then checks what the websocket server
# received and that FreeSWITCH survives the hangup.
#
# Found while writing this: in stereo or mixed mode the module sends no audio at all while one direction is
# silent (a parked leg that writes nothing gave 0 bytes; mono gave the full stream). On a bridged call with
# audio both ways it is exact: 6 s forked = 384,000 bytes.
set -u
REPORT=/tmp/ws-report.jsonl
fail=0
pass() { echo "PASS $*"; }
bad() { echo "FAIL $*"; fail=1; }

rm -f "$REPORT"
python3 /src/test/smoke/ws_server.py 127.0.0.1 8080 "$REPORT" &
freeswitch -nf -nonat -nc >/dev/null 2>&1 &

for _ in $(seq 120); do fs_cli -x status >/dev/null 2>&1 && break; sleep 0.5; done
for _ in $(seq 120); do [ "$(fs_cli -x 'sofia status' | grep -c RUNNING)" -ge 2 ] && break; sleep 0.5; done
fs_cli -x version | head -1

[ "$(fs_cli -x 'module_exists mod_audio_fork')" = "true" ] && pass "module loaded" || bad "module not loaded"
fs_cli -x "uuid_audio_fork" | grep -q USAGE && pass "uuid_audio_fork API registered" || bad "uuid_audio_fork API missing"

ip=$(fs_cli -x 'global_getvar local_ip_v4')
uuid=$(fs_cli -x "originate sofia/internal/fork_tone@$ip:5080 &bridge(sofia/internal/fork_tone@$ip:5080)" | sed -n 's/^+OK \([0-9a-f-]*\).*/\1/p')
[ -n "$uuid" ] && pass "bridged SIP call up ($uuid)" || { bad "originate failed"; exit 1; }
sleep 2

reply=$(fs_cli -x "uuid_audio_fork $uuid start ws://127.0.0.1:8080/stream stereo 16k {\"account_id\":\"a1b2c3\"}")
echo "$reply" | grep -q '^+OK' && pass "fork started: $reply" || bad "fork start: $reply"
fs_cli -x "uuid_buglist $uuid" | grep -q audio_fork && pass "media bug attached" || bad "no audio_fork media bug"
sleep 4
fs_cli -x "uuid_audio_fork $uuid stop" >/dev/null
sleep 1
fs_cli -x "uuid_kill $uuid" >/dev/null
sleep 3

fs_cli -x status >/dev/null 2>&1 && pass "freeswitch still running after hangup" || bad "freeswitch died"

python3 - "$REPORT" <<'PY' || fail=1
import json, sys
rows = [json.loads(line) for line in open(sys.argv[1])] if __import__("os").path.exists(sys.argv[1]) else []
ok = True
def check(cond, text):
    global ok
    print(("PASS " if cond else "FAIL ") + text)
    ok = ok and cond
check(len(rows) == 1 and "error" not in rows[0], f"one websocket session ({rows})" if not rows or "error" in rows[0] else "one websocket session")
if rows and "error" not in rows[0]:
    r = rows[0]
    check(r["protocol"] == "audio.drachtio.org", f"subprotocol {r['protocol']!r}")
    meta = [t for t in r["texts"] if "a1b2c3" in t]
    check(bool(meta), f"metadata received: {r['texts'][:1]}")
    seconds = r["audio_bytes"] / (16000 * 2 * 2)
    check(3.8 <= seconds <= 4.3, f"{r['audio_bytes']} bytes = {seconds:.2f} s of stereo 16 kHz audio (expected about 4 s)")
    check(min(r["peak_left"], r["peak_right"]) > 1000, f"tone on both channels: peaks left {r['peak_left']}, right {r['peak_right']}")
sys.exit(0 if ok else 1)
PY

[ $fail -eq 0 ] && echo "all passed" || echo "FAILED"
exit $fail
