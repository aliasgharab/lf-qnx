#!/usr/bin/env bash
# Copy a QNX binary into the QEMU VM and run it as root.
#
#   scripts/deploy.sh <binary> [args...]        # copies to /tmp/<name> on the VM and runs it
#   scripts/deploy.sh --fetch <remote> [local]  # copy a file back (e.g. a CSV or a trace)
#
# VM address: $QNX_VM_IP, else asked from mkqnximage in $QNX_VM_DIR (default ~/qnx-vm).
# SSH key: $QNX_VM_KEY (default ~/.ssh/qnxvm_ed25519).
set -euo pipefail

SDP=${QNX_SDP:-$HOME/qnx800}
VM_DIR=${QNX_VM_DIR:-$HOME/qnx-vm}
KEY=${QNX_VM_KEY:-$HOME/.ssh/qnxvm_ed25519}
SSH_OPT=(-i "$KEY" -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$VM_DIR/known_hosts"
         -o ConnectTimeout=10 -o LogLevel=ERROR)

vm_ip() {
  if [ -n "${QNX_VM_IP:-}" ]; then echo "$QNX_VM_IP"; return; fi
  # shellcheck disable=SC1091
  source "$SDP/qnxsdp-env.sh" >/dev/null
  local ip
  ip=$(cd "$VM_DIR" && mkqnximage --getip 2>/dev/null | grep -oE '([0-9]+\.){3}[0-9]+' | head -1) || true
  [ -n "$ip" ] || { echo "VM IP not found. Is the VM running? (mkqnximage --run=-h in $VM_DIR)" >&2; exit 1; }
  echo "$ip"
}

[ $# -ge 1 ] || { sed -n '2,8p' "$0"; exit 2; }
ip=$(vm_ip)

if [ "$1" = --fetch ]; then
  scp "${SSH_OPT[@]}" "root@$ip:$2" "${3:-.}"
  exit
fi

bin=$(realpath "$1"); shift
name=$(basename "$bin")
# Upload under a temporary name, then rename: QNX refuses to overwrite a binary that just ran.
scp -q "${SSH_OPT[@]}" "$bin" "root@$ip:/tmp/.$name.new"
ssh "${SSH_OPT[@]}" "root@$ip" "mv -f /tmp/.$name.new /tmp/$name && chmod +x /tmp/$name && /tmp/$name $*"
