#!/usr/bin/env bash
# Smoke and behaviour tests for every tool. Runs without root and without changing your system:
# everything happens in a temporary folder with a temporary HOME.
#   tests/run.sh
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/bin"
T="$(mktemp -d)"
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT
export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_STATE_HOME="$T/home/.state" XDG_DATA_HOME="$T/home/.data" NO_COLOR=1
mkdir -p "$HOME"
unset PIP_CONFIG_FILE PIP_INDEX_URL HF_ENDPOINT GOPROXY
pass=0; fail=0

ok()   { pass=$((pass + 1)); printf '  \033[32m✓\033[0m %s\n' "$1"; }
bad()  { fail=$((fail + 1)); printf '  \033[31m✗ %s\033[0m\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/      /' | head -20; }
check() { # check "description" command... ; passes if the command exits 0
  local d="$1"; shift
  local out; if out="$("$@" 2>&1)"; then ok "$d"; else bad "$d" "$out"; fi
}
has()  { # has "description" "needle" command... ; passes if output contains needle
  local d="$1" n="$2"; shift 2
  local out; out="$("$@" 2>&1)"
  if grep -qF -- "$n" <<<"$out"; then ok "$d"; else bad "$d (expected: $n)" "$out"; fi
}

echo "syntax (Python 3.8 compatible) and --help"
for f in "$BIN"/*; do
  [ -f "$f" ] || continue
  t="$(basename "$f")"
  check "$t: parses as Python 3.8" python3 -c "import ast,sys; ast.parse(open(sys.argv[1]).read(), feature_version=(3, 8))" "$f"
  check "$t --help" "$f" --help
done

echo "sysinfo"
check "json output" bash -c "'$BIN/sysinfo' --json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d[\"memory\"][\"total\"] > 0'"

echo "portwho"
P="$("$BIN/portwho" --free)"
python3 -m http.server "$P" --bind 127.0.0.1 >/dev/null 2>&1 &
for _ in 1 2 3 4 5 6 7 8 9 10; do "$BIN/portwho" --free "$P" >/dev/null || break; sleep 0.3; done
has "finds a listening server" "http.server" "$BIN/portwho" "$P"
check "frees the port" "$BIN/portwho" --kill "$P" -y

echo "gpu (with a fake nvidia-smi)"
export NVIDIA_SMI="$ROOT/tests/fake-nvidia-smi"
has "status" "2 of 4 GPU(s) free" "$BIN/gpu"
has "free picks idle GPUs" "0,2" "$BIN/gpu" free -n 2
check "free fails when not enough" bash -c "! '$BIN/gpu' free -n 3"
has "wait runs the command on free GPUs" "CVD=0,2" "$BIN/gpu" wait -n 2 --interval 0.1 -- bash -c 'echo CVD=$CUDA_VISIBLE_DEVICES'
unset NVIDIA_SMI

echo "notify"
python3 - "$T/posts" <<'EOF' &
import http.server, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        open(sys.argv[1], "a").write(self.rfile.read(int(self.headers["Content-Length"])).decode() + "\n")
        self.send_response(200); self.end_headers(); self.wfile.write(b"{}")
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", 0), H); open(sys.argv[1] + ".port", "w").write(str(s.server_port)); s.serve_forever()
EOF
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -f "$T/posts.port" ] && break; sleep 0.2; done
NOTIFY_WEBHOOK_URL="http://127.0.0.1:$(cat "$T/posts.port")/"
export NOTIFY_WEBHOOK_URL
check "passes the exit code through" bash -c "'$BIN/notify' -- bash -c 'exit 3'; [ \$? -eq 3 ]"
has "webhook received the result" '"exit_code": 3' cat "$T/posts"
check "plain message" "$BIN/notify" "hello from tests"
unset NOTIFY_WEBHOOK_URL

echo "bgrun"
export BGRUN_DIR="$T/bgrun"
check "start a job" "$BIN/bgrun" -n t1 -- bash -c 'echo working; sleep 1; echo finished'
has "is listed as running" "running" "$BIN/bgrun" ls
sleep 1.5
has "is done afterwards" "done" "$BIN/bgrun" ls
has "log has the output" "finished" "$BIN/bgrun" log t1
"$BIN/bgrun" -n t2 -- bash -c 'sleep 60 & sleep 60' >/dev/null
check "kill stops the whole job" bash -c "'$BIN/bgrun' kill t2 && ! pgrep -f 'sleep 6[0]' >/dev/null"
check "clean" "$BIN/bgrun" clean

echo "diskuse"
mkdir -p "$T/du/big" "$T/du/small"; head -c 2000000 /dev/zero > "$T/du/big/f"; echo x > "$T/du/small/g"
has "biggest folder first" "big/" bash -c "'$BIN/diskuse' '$T/du' | head -2"
has "biggest files" "big/f" "$BIN/diskuse" "$T/du" --files

echo "dupes"
mkdir -p "$T/dp/a" "$T/dp/b"; head -c 100000 /dev/urandom > "$T/dp/a/x"; cp "$T/dp/a/x" "$T/dp/b/y"; echo other > "$T/dp/b/z"
has "finds the duplicate" "1 group(s)" "$BIN/dupes" "$T/dp"
check "hard-links it" "$BIN/dupes" "$T/dp" --link -y
check "content intact, now one inode" bash -c "cmp '$T/dp/a/x' '$T/dp/b/y' && [ \$(stat -c %i '$T/dp/a/x') = \$(stat -c %i '$T/dp/b/y') ]"

echo "extract"
mkdir -p "$T/ex/proj/sub"; echo a > "$T/ex/proj/a"; echo b > "$T/ex/proj/sub/b"
(cd "$T/ex" && "$BIN/extract" --pack p.tar.gz proj >/dev/null && "$BIN/extract" --pack p.zip proj >/dev/null && rm -rf proj)
check "tar.gz round trip" bash -c "cd '$T/ex' && '$BIN/extract' p.tar.gz >/dev/null && [ -f proj/sub/b ]"
check "zip goes into its own folder" bash -c "cd '$T/ex' && '$BIN/extract' p.zip >/dev/null && [ -f proj-2/sub/b ]"
python3 - "$T/ex/evil.tar" <<'EOF'
import tarfile, io, sys
with tarfile.open(sys.argv[1], "w") as t:
    for n in ["../escape.txt", "ok.txt"]:
        i = tarfile.TarInfo(n); i.size = 1; t.addfile(i, io.BytesIO(b"x"))
EOF
"$BIN/extract" "$T/ex/evil.tar" >/dev/null 2>&1
check "refuses paths outside the folder" bash -c "[ ! -e '$T/escape.txt' ] && [ -f '$T/ex/evil/ok.txt' ]"

echo "snapback"
if command -v rsync >/dev/null; then
  mkdir -p "$T/sb/src"; head -c 1000000 /dev/urandom > "$T/sb/src/data"; echo v1 > "$T/sb/src/note"
  "$BIN/snapback" "$T/sb/src" "$T/sb/bk" >/dev/null; sleep 1.1; echo v2 > "$T/sb/src/note"; "$BIN/snapback" "$T/sb/src" "$T/sb/bk" >/dev/null
  check "two snapshots, unchanged file shared" bash -c "[ \$(ls -d '$T'/sb/bk/20* | wc -l) = 2 ] && [ \$(stat -c %h '$T/sb/bk/latest/data') = 2 ]"
  has "latest has the new version" "v2" cat "$T/sb/bk/latest/note"
else
  echo "  - skipped (rsync not installed)"
fi

echo "mirror (in the temporary HOME)"
printf 'channels:\n  - conda-forge\nssl_verify: true\n' > "$HOME/.condarc"
check "use tuna" "$BIN/mirror" use tuna
has "pip configured" "tuna.tsinghua" cat "$XDG_CONFIG_HOME/pip/pip.conf"
has "conda configured" "tuna.tsinghua.edu.cn/anaconda/pkgs/main" cat "$HOME/.condarc"
check "reset" "$BIN/mirror" reset
has "conda channels restored" "conda-forge" cat "$HOME/.condarc"
check "pip back to default" bash -c "! grep -q index-url '$XDG_CONFIG_HOME/pip/pip.conf'"

echo "onchange"
mkdir -p "$T/oc"; echo 1 > "$T/oc/a.py"
(cd "$T/oc" && timeout 4 "$BIN/onchange" --no-initial -e py -- bash -c 'echo RAN >> runs.txt' >/dev/null 2>&1) &
sleep 1.2; echo 2 > "$T/oc/a.py"; echo ignored > "$T/oc/notes.txt"; sleep 2.5; wait $! 2>/dev/null
check "ran once for the .py change" bash -c "[ \$(grep -c RAN '$T/oc/runs.txt') = 1 ]"

echo "autorun (dry run only)"
has "builds a schedule" "0 9 * * 1-5" "$BIN/autorun" add t --at "weekdays 9am" --backend cron --dry-run -- echo hi
check "rejects a bad schedule" bash -c "! '$BIN/autorun' add t --at 'banana' --backend cron --dry-run -- echo hi"

echo "cleanup / netcheck"
check "cleanup report runs" "$BIN/cleanup"
check "netcheck runs" "$BIN/netcheck" --quick

echo
if [ "$fail" -eq 0 ]; then printf '\033[32mall %d checks passed\033[0m\n' "$pass"; else printf '\033[31m%d failed\033[0m, %d passed\n' "$fail" "$pass"; fi
[ "$fail" -eq 0 ]
