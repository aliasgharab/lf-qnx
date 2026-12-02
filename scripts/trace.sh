#!/usr/bin/env bash
# Capture a QNX kernel event trace (tracelogger) on the VM, optionally while running a program,
# and decode it on the host with traceprinter.
#
#   scripts/trace.sh <seconds> [<binary> [args...]]
#
# Output: results/trace/<label>-<time>.kev (raw, for System Profiler) and .txt (traceprinter).
# Options were checked against `use tracelogger` on the QNX 8.0 VM (2026-11-30):
#   -w wide events, -s <seconds> timed mode, -f <file> output file.
# VM address / key: same variables as scripts/deploy.sh.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
SDP=${QNX_SDP:-$HOME/qnx800}
VM_DIR=${QNX_VM_DIR:-$HOME/qnx-vm}
KEY=${QNX_VM_KEY:-$HOME/.ssh/qnxvm_ed25519}
SSH_OPT=(-i "$KEY" -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$VM_DIR/known_hosts"
         -o ConnectTimeout=10 -o LogLevel=ERROR)

[ $# -ge 1 ] || { sed -n '2,10p' "$0"; exit 2; }
secs=$1; shift
# shellcheck disable=SC1091
source "$SDP/qnxsdp-env.sh" >/dev/null
ip=${QNX_VM_IP:-$(cd "$VM_DIR" && mkqnximage --getip 2>/dev/null | grep -oE '([0-9]+\.){3}[0-9]+' | head -1)}
[ -n "$ip" ] || { echo "VM IP not found. Is the VM running?" >&2; exit 1; }

label=idle; run=""
if [ $# -ge 1 ]; then
  bin=$(realpath "$1"); shift
  label=$(basename "$bin")
  scp -q "${SSH_OPT[@]}" "$bin" "root@$ip:/tmp/$label"
  run="chmod +x /tmp/$label && /tmp/$label $*;"
fi

stamp=$(date +%Y%m%d-%H%M%S)
remote=/tmp/trace-$stamp.kev
outdir="$REPO/results/trace"; mkdir -p "$outdir"
base="$outdir/$label-$stamp"

echo "== tracing ${secs}s on $ip${run:+ while running $label}"
# tracelogger runs in the background for the timed window; the program (if any) runs inside it.
ssh "${SSH_OPT[@]}" "root@$ip" \
  "tracelogger -w -s $secs -f $remote >/dev/null 2>&1 & tl=\$!; sleep 0.3; $run wait \$tl"
scp -q "${SSH_OPT[@]}" "root@$ip:$remote" "$base.kev"
ssh "${SSH_OPT[@]}" "root@$ip" "rm -f $remote"
traceprinter -f "$base.kev" > "$base.txt"
echo "== $(grep -c . "$base.txt") lines decoded"
echo "$base.kev"
echo "$base.txt"
