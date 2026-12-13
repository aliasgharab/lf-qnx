# Demo video script (~2 min 50 s)

Target: public YouTube video under 3 minutes, no copyrighted music,
showing LF running on QNX 8.0. Star with the trace timeline (the moving
visual); graphs support it, never lead with them.

## Shot list (record in this order)

1. **0:00–0:25 — The port exists.** Terminal: `scripts/build.sh examples/HelloWorld.lf`
   then `scripts/deploy.sh build/qnx/HelloWorld/HelloWorld`.
   On screen: `Hello World.` from the QNX VM. Voiceover: "Lingua Franca's C
   runtime, running on QNX 8.0 in QEMU. Upstream reactor-c has no QNX
   platform — this repo adds one."
2. **0:25–0:50 — What the QNX layer does.** Editor/code view of
   `runtime/reactor-c/.../lf_qnx_support.c` (priority clamp 11–20) and the
   deadline mapping in `reactor_threaded.c`. Voiceover: monotonic clock in
   both places, absolute sleeps, priorities capped below the drivers,
   deadlines mapped to kernel priorities.
3. **0:50–1:35 — The moving visual: kernel trace.** Open the System Profiler
   (or the traceprinter output) for a Pipeline run captured with
   `scripts/trace.sh 13 build/qnx/Pipeline/Pipeline`. Scroll the timeline:
   sensor/perception/control thread events firing every 10 ms, priorities
   visible per thread. Voiceover: "This is the QNX kernel trace of the demo
   pipeline — reactions every 10 ms, on the monotonic clock."
4. **1:35–2:05 — Deadlines under stress.** Show `results/raw/20261212-182936/lateness_timeseries.png`
   (plain vs deadline-mapped). Voiceover: "Two busy loops saturate both
   CPUs. Plain: median lateness about 2 ms. With the deadline mapped to a
   kernel priority: about 1 ms — it sits on the 1 ms system tick. Same
   program, same load; the only difference is the priority the deadline
   buys." (Numbers: mean 1863 µs vs 1004 µs, median 1991 µs vs 996 µs.)
5. **2:05–2:30 — Determinism.** Terminal: `scripts/determinism.sh build/qnx/Pipeline/Pipeline 3`
   (record a 3-run version; the committed evidence is 20/20 runs, one hash
   `01228614…692`). Voiceover: "LF guarantees the same logical output for
   the same input — 20 runs on QNX, one hash. And if a deadline ever is
   missed, the safe-stop handler zeroes the command instead of acting late."
   Run Pipeline once more full-screen afterwards so the CSV stream scrolls.
6. **2:30–2:50 — Close.** Show repo page/README evidence table.
   Voiceover: "QNX platform layer for reactor-c, measured — submitted for
   upstreaming. Repo and results linked below."

## Recording notes

- Build everything *before* recording; deploy.sh uploads are quick on the VM.
- Keep the VM window and terminal in one full-screen terminal; no desktop footage.
- If System Profiler is unavailable in the recording VM, use the
  traceprinter `.txt` from `results/trace/` and scroll it — still a moving
  timeline of thread events.
- Rehearse the stress numbers from the committed summaries only
  (`results/raw/20261212-182936/summary.md`); do not re-run benchmarks on camera.
