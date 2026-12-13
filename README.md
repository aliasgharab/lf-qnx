# lf-qnx — Lingua Franca's C runtime on QNX 8.0

`lf-qnx` ports the C runtime of [Lingua Franca](https://www.lf-lang.org/)
(`reactor-c`) to **QNX 8.0** with a QNX-native platform layer, and measures
whether LF deadlines still hold in physical time there. Lingua Franca
guarantees logical order regardless of scheduling; whether deadlines are met
depends on the OS. This project makes the QNX layer real-time-aware:

- **Monotonic physical time, used consistently** — `CLOCK_MONOTONIC` for
  reading time *and* for the condition variables (`pthread_condattr_setclock`),
  so the clock cannot jump and timed waits cannot mismatch. (Changing only
  one of the two makes every timed wait return immediately.)
- **Absolute-time sleeps** — `clock_nanosleep(..., TIMER_ABSTIME, ...)` in the
  single-threaded sleep path, so preemption between reading the clock and
  sleeping does not add jitter.
- **Real-time priorities that stay below system drivers** — `lf_thread_set_priority`
  / `lf_thread_set_scheduling_policy` with `SCHED_FIFO`/`SCHED_RR`, clamped on
  QNX to priorities 11–20: above normal programs (10, `SCHED_RR`) and below
  drivers such as io-sock and disk (21 on the QEMU image). The clamp bounds
  are overridable (`-DQNX_MAX_LF_PRIORITY=…`).
- **Deadline → OS priority mapping** — with `LF_DEADLINE_PRIORITIES` defined,
  a worker thread raises its own OS priority from the reaction's inferred
  deadline (its own, or the earliest downstream one — the same inference the
  GEDF_NP scheduler already computes) *before* the reaction and any deadline
  handler run. Shorter deadline, higher priority. Don't mix this with manual
  priority calls in reactions.
- **CPU affinity** via `ThreadCtl(_NTO_TCTL_RUNMASK)`.

Everything else reuses reactor-c's own POSIX threads, clock and atomics code;
only the QNX-specific pieces are new, so the layer fits upstream's structure.

## Prior art

Berkeley's LF group already has a basic QNX layer in the EMSOFT'25 artifact
([icyphy/emsoft25](https://github.com/icyphy/emsoft25)), credited here as
prior art. It covers clock/sleep/pthreads on a Raspberry Pi 4 but has no
priorities or scheduling, uses relative sleeps, and was never upstreamed
(the repo carries no licence, so nothing was copied from it — it was read as
a reference only). What this project adds: priorities and scheduling
(including the deadline→priority mapping above), a consistently monotonic
clock, absolute-time sleeps, QNX 8.0 on x86_64 (QEMU), measured results, and
packaging aimed at upstream.

## Requirements

- **lfc 0.13.0** (the Lingua Franca compiler) on the host `PATH`
- **QNX SDP 8.0** (Build 141 used here) — `~/qnx800` by default, or set `QNX_SDP`
- A runnable QNX 8.0 x86_64 target: the results below are from a QEMU/KVM VM
  (2 CPUs, 2 GB RAM) built with `mkqnximage`, reached over SSH as root
- For host comparisons: any Linux x86_64 host

## Build and run

```sh
# QNX build (cross-compiles with qcc via toolchain/qnx-x86_64.cmake)
scripts/build.sh examples/HelloWorld.lf
# -> build/qnx/HelloWorld/HelloWorld

# Run it on the VM
scripts/deploy.sh build/qnx/HelloWorld/HelloWorld

# Host build for comparison (uses runtime/reactor-c too)
scripts/build.sh --host examples/Timer.lf
./build/host/Timer/Timer

# Single-threaded fallback, and extra lfc flags after --
scripts/build.sh --single-threaded examples/Timer.lf
scripts/build.sh examples/Priority.lf -- --tracing -w 4

# Determinism: run a program N times on the VM, hash the logical output
scripts/determinism.sh build/qnx/Pipeline/Pipeline 20

# Kernel trace of a run (tracelogger on the VM, traceprinter on the host)
scripts/trace.sh 13 build/qnx/Pipeline/Pipeline
```

`scripts/build.sh` builds against the vendored runtime in `runtime/reactor-c`
automatically (see `runtime/README.md` for provenance); the `.lf` file must
live inside this repo. Variants (`-st`, `-debug`) are kept in separate build
folders so they can be compared.

## Programs

| File | What it shows |
|---|---|
| `examples/HelloWorld.lf` | Smallest LF program on QNX |
| `examples/Timer.lf` | Logical vs physical time at 1 s ticks |
| `examples/Priority.lf` | Manual `lf_thread_set_scheduling_policy` call; inspect with `pidin -p Priority` on the VM |
| `bench/Lateness.lf` | 10 ms timer printing `logical,physical,lateness` CSV |
| `bench/DeadlineLateness.lf` | Same, with a 10 ms reaction deadline and `LF_DEADLINE_PRIORITIES` on |
| `bench/tick.c` | Prints `ClockPeriod()` (the system tick) |
| `demo/Pipeline.lf` | Sensor → Perception → Control: seeded sensor replay, smoothing, clamped command with a 20 ms deadline and a safe-stop handler that zeroes the command on a miss |

## Results (QNX 8.0 QEMU x86_64, 2 CPUs, 1 ms tick)

Lateness is physical − logical time at reaction start; LF counts a deadline
miss when a reaction *starts* after tag + deadline. QEMU adds noise, so all
comparisons are inside the same VM.

| Experiment | Result |
|---|---|
| Idle, 10 ms timer (`bench/idle.matrix`, 3 runs) | mean 728 µs, median 721 µs — the ~1 ms system tick floor |
| Stressed (2 busy loops), workers at normal priority | mean 2137 µs, median 2007 µs (5 runs) |
| Stressed, workers raised to real-time priority 15 (`on -p 15f`) | mean 627 µs, median 588 µs (5 runs) |
| Stressed, **deadline-mapped** (`bench/deadline.matrix`, 10 ms deadline) | mean 1004 µs, median 996 µs (3 runs) vs plain 1863/1991 µs in the same matrix |
| Single-threaded stressed, relative vs absolute sleep | mean 2093 µs vs 2074 µs — no drift either way, as expected: this path recomputes `target − now` each sleep; absolute sleeps only help when preempted in between |
| Determinism (`demo/Pipeline.lf`, 20 idle runs) | all 20 logical outputs identical, SHA-256 `01228614…692` (1201 lines each) |
| Tick tuning | `ClockPeriod()` is **read-only on QNX 8.0** (returns ENOTSUP if passed a new value) — confirmed on the VM, so the 1 ms floor cannot be tuned away at runtime here |

Raw CSVs, summaries and plots are in `results/raw/` (per-experiment folders
with `summary.md` and lateness PNGs from `bench/plot.py` in the workbench).
Kernel traces land in `results/trace/` (raw `.kev`/`.txt` are git-ignored;
open the `.kev` in System Profiler for the timeline used in the demo video).

## What changed relative to upstream reactor-c

`runtime/reactor-c` starts from upstream commit `b6fd23cd` (the runtime
bundled with lfc 0.13.0), added in one unmodified commit. Every QNX change
after that is a separate commit, so

```sh
git log -p -- runtime/reactor-c
```

shows exactly the port's diff against upstream: QNX platform selection in
CMake and the header chain, the new `lf_qnx_support.{h,c}` platform layer,
monotonic-clock and absolute-sleep changes, `ThreadCtl` CPU affinity,
priority clamping, and the deadline→priority mapping in the threaded worker
loop. This repo is packaged to be proposed upstream as QNX support for
reactor-c; the submission links that upstream issue.

## Repository layout

```
examples/     HelloWorld, Timer, Priority
bench/        Lateness benchmarks, tick probe, *.matrix run configs
demo/         Pipeline.lf (video demo program)
runtime/      vendored reactor-c + provenance README
toolchain/    qnx-x86_64.cmake (qcc cross toolchain)
scripts/      build.sh, deploy.sh, trace.sh, determinism.sh
results/      raw CSVs, summaries, plots, traces
docs/         video script
```

## Licence

BSD 2-Clause (see `LICENSE`), matching Lingua Franca. The vendored reactor-c
is BSD 2-Clause by its authors; see `runtime/reactor-c/LICENSE.md`.

Build plumbing (toolchain file, build/deploy/trace scripts, benchmark
harness) was AI-assisted under the author's review; the QNX platform layer,
programs and measurements are the author's own work.

## Limitations

- Tested on QEMU/KVM only (2 CPUs, 1 ms tick); no physical QNX hardware run yet.
- The deadline→priority mapping must not be mixed with manual priority calls
  in reactions, and it raises priorities only within the clamped 11–20 band.
- A deadline safe-stop is a physical-time event by design: under load it
  legitimately changes outputs (command forced to 0), so determinism checks
  are run idle.
