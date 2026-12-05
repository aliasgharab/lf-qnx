#!/usr/bin/env bash
# Build a Lingua Franca program for QNX 8.0 x86_64 (or natively for the host).
#
#   scripts/build.sh [options] <file.lf>
#     --host              build for this machine instead of QNX (for the Linux comparison)
#     --runtime <dir>     use this reactor-c checkout instead of lfc's bundled runtime
#                         (default: ./runtime/reactor-c if it exists, else the bundled one)
#     --single-threaded   single-threaded runtime (the fallback)
#     --debug             CMake Debug build (default: Release)
#     -- <lfc args...>    anything after -- goes straight to lfc (e.g. --tracing, -w 4)
#
# Steps: lfc generates C (no compile) → CMake configures it with the qcc toolchain file
#        → build. Output: build/<qnx|host>/<Name>[-st][-debug]/<Name>, printed on the last line.
# Needs: lfc on PATH; for QNX, ~/qnx800 (or QNX_SDP) with qnxsdp-env.sh.
# The .lf file must be inside this repo (examples/, bench/, demo/): lfc 0.13.0 crashes
# when the source sits outside the folder that holds the output path.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
SDP=${QNX_SDP:-$HOME/qnx800}
target=qnx; runtime=""; build_type=Release; lfc_args=(); variant=""

while [ $# -gt 0 ]; do
  case "$1" in
    --host) target=host; shift ;;
    --runtime) runtime=$(realpath "$2"); shift 2 ;;
    --single-threaded) lfc_args+=(--single-threaded); variant+="-st"; shift ;;
    --debug) build_type=Debug; variant+="-debug"; shift ;;
    --) shift; lfc_args+=("$@"); break ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) lf_file=$(realpath "$1"); shift ;;
  esac
done
[ -n "${lf_file:-}" ] || { sed -n '2,17p' "$0"; exit 2; }
[ -z "$runtime" ] && [ -f "$REPO/runtime/reactor-c/CMakeLists.txt" ] && runtime="$REPO/runtime/reactor-c"
[ -n "$runtime" ] && lfc_args+=(--external-runtime-path="$runtime")

name=$(basename "$lf_file" .lf)
gen="$REPO/build/lf-gen/$target$variant"   # lfc output root (src-gen/ lands here), one per variant
out="$REPO/build/$target/$name$variant"    # CMake build dir; binary ends up here (-st / -debug variants kept apart)

mkdir -p "$gen"   # lfc refuses an output path that doesn't exist yet
echo "== lfc: generating C for $name (${runtime:-bundled runtime})"
# The JVM warnings about sun.misc.Unsafe come from lfc's libraries and are harmless.
lfc --no-compile -o "$gen" "${lfc_args[@]}" "$lf_file" 2> >(grep -v '^WARNING' >&2)

# lfc mirrors the source path under src-gen/ (examples/Foo.lf → src-gen/examples/Foo), so look it up.
src_dir=$(find "$gen/src-gen" -type f -name CMakeLists.txt -path "*/$name/CMakeLists.txt" \
            -printf '%T@ %h\n' 2>/dev/null | sort -rn | head -1 | cut -d' ' -f2-)
[ -n "$src_dir" ] || { echo "lfc produced no CMake project for $name under $gen/src-gen" >&2; exit 1; }
cmake_args=(-S "$src_dir" -B "$out" -DCMAKE_BUILD_TYPE="$build_type")
if [ "$target" = qnx ]; then
  [ -f "$SDP/qnxsdp-env.sh" ] || { echo "QNX SDP not found at $SDP (set QNX_SDP)" >&2; exit 1; }
  # shellcheck disable=SC1091
  source "$SDP/qnxsdp-env.sh" >/dev/null
  cmake_args+=(-DCMAKE_TOOLCHAIN_FILE="$REPO/toolchain/qnx-x86_64.cmake")
fi

echo "== cmake: configuring for $target"
cmake "${cmake_args[@]}" >/dev/null
echo "== cmake: building"
cmake --build "$out" -j "$(nproc)"
echo "$out/$name"
