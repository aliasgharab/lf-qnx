# lf-qnx

A QNX 8.0 platform layer for the C runtime
([`reactor-c`](https://github.com/lf-lang/reactor-c)) of
[Lingua Franca](https://www.lf-lang.org/), with measurements of how LF
deadlines behave in physical time on QNX. Upstream proposal:
[lf-lang/reactor-c#614](https://github.com/lf-lang/reactor-c/issues/614).

Lingua Franca guarantees logical ordering regardless of scheduling; meeting
a physical deadline depends on the OS. This port therefore handles QNX time
and scheduling explicitly:

- **Monotonic time, used consistently** — `CLOCK_MONOTONIC` for clock reads
  and for condition variables (`pthread_condattr_setclock`), so timed waits
  cannot mismatch the clock.
- **Absolute-time sleeps** — `clock_nanosleep(..., TIMER_ABSTIME, ...)` in
  the single-threaded sleep path.
- **Real-time priorities** — `lf_thread_set_priority` /
  `lf_thread_set_scheduling_policy` with `SCHED_FIFO`/`SCHED_RR`, clamped on
  QNX to 11–20: above normal programs (10) and below system drivers such as
  io-sock (21 on the test image). Override with `-DQNX_MAX_LF_PRIORITY=…`.
- **Deadline → priority mapping** — with `LF_DEADLINE_PRIORITIES` defined, a
  worker raises its OS priority from the reaction's inferred deadline
  (its own, or the earliest downstream one) before the reaction and any
  deadline handler run. Shorter deadline, higher priority. Do not combine
  this with manual priority calls in reactions.
- **CPU affinity** via `ThreadCtl(_NTO_TCTL_RUNMASK)`.

Everything else reuses upstream reactor-c's POSIX threads, clock and atomics
code; only the pieces above are QNX-specific.

## Requirements

- **lfc 0.13.0** on the host `PATH`
- **QNX SDP 8.0** (Build 141 tested) — `~/qnx800` by default, or set `QNX_SDP`
- A QNX 8.0 x86_64 target — results below are from QEMU/KVM (2 CPUs, 2 GB
  RAM, 1 ms tick), reached over SSH as root

## Build and run

```sh
scripts/build.sh examples/HelloWorld.lf      # -> build/qnx/HelloWorld/HelloWorld
scripts/deploy.sh build/qnx/HelloWorld/HelloWorld

scripts/build.sh --host examples/Timer.lf    # host build, for comparison
scripts/build.sh --single-threaded examples/Timer.lf
scripts/build.sh examples/Priority.lf -- --tracing -w 4   # extra lfc flags after --

scripts/determinism.sh build/qnx/Pipeline/Pipeline 20    # N runs, hash logical output
scripts/trace.sh 13 build/qnx/Pipeline/Pipeline          # kernel trace of a run
```

`scripts/build.sh` builds against the vendored runtime in
`runtime/reactor-c` (see `runtime/README.md` for provenance). The `.lf` file
must live inside this repo. Build variants (`-st`, `-debug`) use separate
output folders.

## Programs

| File | Description |
|---|---|
| `examples/HelloWorld.lf` | Smallest LF program on QNX |
| `examples/Timer.lf` | Logical vs physical time at 1 s ticks |
| `examples/Priority.lf` | Manual `lf_thread_set_scheduling_policy` call (check with `pidin -p Priority` on the VM) |
| `bench/Lateness.lf` | 10 ms timer printing `logical,physical,lateness` CSV |
| `bench/DeadlineLateness.lf` | Same, with a 10 ms reaction deadline and `LF_DEADLINE_PRIORITIES` |
| `bench/tick.c` | Prints `ClockPeriod()` (the system tick) |
| `demo/Pipeline.lf` | Sensor → Perception → Control pipeline: seeded sensor replay, smoothing, clamped command with a 20 ms deadline and a safe-stop handler |

## Results

QNX 8.0 on QEMU x86_64, 2 CPUs, 1 ms tick. Lateness is physical − logical
time at reaction start. Comparisons are within the same VM run.

| Experiment | Result |
|---|---|
| Idle, 10 ms timer (`bench/idle.matrix`, 3 runs) | Mean 728 µs, median 721 µs — the ~1 ms tick floor |
| Stressed (2 busy loops), normal priority | Mean 2137 µs, median 2007 µs (5 runs) |
| Stressed, workers at real-time priority 15 (`on -p 15f`) | Mean 627 µs, median 588 µs (5 runs) |
| Stressed, deadline-mapped (`bench/deadline.matrix`, 10 ms deadline) | Mean 1004 µs, median 996 µs (3 runs), vs 1863/1991 µs plain in the same matrix |
| Single-threaded, stressed: relative vs absolute sleep | Mean 2093 µs vs 2074 µs; this path recomputes `target − now` each sleep, so absolute sleeps only help if preempted in between |
| Determinism (`demo/Pipeline.lf`, 20 idle runs) | All 20 logical outputs identical (1201 lines each) |
| Tick tuning | `ClockPeriod()` is read-only on QNX 8.0 (new values return `ENOTSUP`); the 1 ms floor cannot be tuned away at runtime |

Raw CSVs, per-experiment summaries and lateness plots are in `results/raw/`.
Kernel traces are captured with `scripts/trace.sh`; the raw `.kev`/`.txt`
files are git-ignored.

## Changes relative to upstream reactor-c

`runtime/reactor-c` starts from upstream commit `b6fd23cd` (the runtime
bundled with lfc 0.13.0), added in a single unmodified commit. Every QNX
change after that is a separate commit, so

```sh
git log -p -- runtime/reactor-c
```

shows exactly the port's diff against upstream: QNX platform selection, the
QNX platform layer (`lf_qnx_support.{h,c}`), monotonic-clock and
absolute-sleep changes, CPU affinity, priority clamping, and the
deadline→priority mapping in the threaded worker loop.

## Prior art

Berkeley's LF group published a basic QNX layer in the EMSOFT'25 artifact
([icyphy/emsoft25](https://github.com/icyphy/emsoft25)) for a Raspberry Pi 4:
clock/sleep/pthreads, with no priorities or scheduling. That repository has
no licence; it was read as a reference only and nothing was copied from it.
This project adds real-time priorities and scheduling (including the
deadline→priority mapping), a consistently monotonic clock, absolute-time
sleeps, QNX 8.0 on x86_64, and measured results.

## Repository layout

```
examples/     HelloWorld, Timer, Priority
bench/        Lateness benchmarks, tick probe, *.matrix run configs
demo/         Pipeline.lf
runtime/      vendored reactor-c + provenance README
toolchain/    qnx-x86_64.cmake (qcc cross toolchain)
scripts/      build.sh, deploy.sh, trace.sh, determinism.sh
results/      raw CSVs, summaries, plots, traces
```

## Limitations

- Tested on QEMU/KVM only; no physical QNX hardware run yet.
- The deadline→priority mapping must not be mixed with manual priority calls
  in reactions, and is bounded by the 11–20 clamp.
- A deadline safe-stop is a physical-time event: under load it legitimately
  changes outputs (command forced to 0), so determinism checks are run idle.

## Licence

BSD 2-Clause (see `LICENSE`), matching Lingua Franca. The vendored reactor-c
is BSD 2-Clause by its authors; see `runtime/reactor-c/LICENSE.md`.
