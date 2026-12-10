# Performance baseline

This is a reproducible decode-and-navigation baseline, not a promise that all
machines will produce the same numbers. It is intentionally checked into the
project so regressions can be compared with a known run.

## Render scheduling

The optional stress gate includes a 5K JPEG selection burst and a deliberate
second size bucket for the last selection. It reports actual decode starts per
selection, p95 queue delay for the latest measured selection, and p95 slot time
for cancelled jobs that started. It also times `CGPDFDocument` creation and
`drawPDFPage` separately on a synthetic eight-page PDF.

On 2026-12-06, the arm64 macOS 27.2.1 stress run observed 25.8 ms p95
queue delay for the latest selection and 68.1 ms p95 occupied time for
cancelled jobs that started. The deliberately resized selection performed
two decodes. PDF document open was 0.2 ms p95 and page draw was 1.3 ms p95
for this simple fixture. These queue samples use the underlying render
workers so they can be compared across scheduling changes.

To measure real window behavior, run a development copy with
`LUMAVIEW_RENDER_METRICS=1` and quit it normally to emit the process summary.
Measure cold opens, repeated arrow keys, and mixed-size PDF pages separately.

On 2026-12-07, real-window traces on arm64 macOS 27.2.1 showed two actual
decodes in all six cold image opens where metadata resized the window across a
512-pixel bucket boundary. The 800 × 600 same-bucket control decoded once.
Metadata arrived 18–122 ms after the first decode job completed. The trace
measured job timing. A first-visible-frame comparison requires a separate A/B
run. Version 1.3.7 keeps the current first-frame policy.

A separate single-window sequence included 27 JPEG navigation inputs and
advanced through a mixed-size PDF to page 11. Five visible jobs started.
None was observed cancelled in a slot, and the final selection queued for
about 0.14 ms. This trace leaves multi-window contention and heavier files
unmeasured. Version 1.3.7 keeps its queue settings.

## Long-image render stress

On 2026-12-10, the Apple Silicon macOS 27.2.1 run exercised synthetic
PNG and JPEG images with four distinct checkerboard bands. Each source went
through the visible render coordinator at four zoom demands. The last render
verified all four bands and the 32 Mi pixel output limit. Timings below are
for the highest demand in each run.

| Source | Highest-demand bitmap | Render | Peak process RSS |
| --- | --- | ---: | ---: |
| PNG 848 × 30,000 | 848 × 30,000 | 0.19 s | 360 MiB |
| PNG 900 × 48,000 | 614 × 32,768 | 0.43 s | 358 MiB |
| PNG 1,600 × 64,000 | 819 × 32,768 | 0.99 s | 642 MiB |
| PNG 1,920 × 100,000 | 629 × 32,768 | 1.27 s | 409 MiB |
| PNG 48,000 × 900 | 32,768 × 614 | 0.38 s | 410 MiB |
| JPEG 900 × 48,000 | 614 × 32,768 | 0.44 s | 371 MiB |

Four concurrent PNG view equivalents cancelled all 16 superseded requests.
Each round retained its four latest frames and checked their dimensions and
source fingerprints. These rounds completed in 1.79–2.09 s, with a peak
process RSS of 777 MiB. RSS includes ImageIO's temporary decode buffers.

## 2026-10-15 — Apple M1 Pro / 16 GiB / macOS 27.0.1

To run the current version of the same harness:

```sh
LUMAVIEW_TEST_SCOPE=core LUMAVIEW_RUN_STRESS_TEST=1 ./Scripts/validate-project.sh
```

The harness creates eight distinct hard-linked 5120 × 2880 JPEG paths. For
each 1 / 4 / 8 case it clears the bounded global LRU caches, loads and retains
one display-sized image per simulated document window, measures first-image
time, runs 20 adjacent-image bridge requests, and samples process RSS. The
numbers below are from `tools/StressHarness.swift` on the machine above.

| Concurrent 5K document equivalents | First image | Mean adjacent switch | Incremental RSS | Stage peak RSS |
| --- | ---: | ---: | ---: | ---: |
| 1 | 57 ms | 0.7 ms | 24.1 MiB | 148.4 MiB |
| 4 | 56 ms | 2.4 ms | 7.2 MiB | 155.5 MiB |
| 8 | 51 ms | 11.3 ms | 56.4 MiB | 211.6 MiB |

The complete harness used 371.4 MiB maximum RSS while also generating its
fixtures and exercising 1,800 catalogue entries, 320 previews, 120 adaptive
renders, and cache hot reads. Each visible LumaView window owns its navigation
and render task cancellation; the 24 MiB navigation-preview LRU and 120 MiB
render LRU remain global and bounded across windows.

## Manual 5K window check

Generate physical copies of a 5120 × 2880 image fixture. File-provider volumes
can coalesce hard-linked paths. Open groups of 1, 4, and 8 files in the isolated
app with `⌘⇧O`. Tile the document windows, verify that each file has one window,
and record the time until the first canvas and all canvases are visible. After
each group settles, sample the LumaView process RSS with `ps`. In each window,
navigate Next then Previous or rotate right then left. Confirm that the other
windows retain their selections and viewports.

The window command lifecycle refactor removed the earlier opt-in real-window
XCTest (`testRealOneFourAndEightWindowFiveKRenderingGate`). Current tests cover
Finder-style one-window navigation and independent browser stores. The optional
stress harness measures simulated decode and cache workload. The refactor is
recorded in [commit `8e36d4f`](https://github.com/ixiehao/LumaView/commit/8e36d4f).

## GUI RSS spot check

In the earlier spot check, the Debug application opened up to eight real,
distinct 5K images. After each group had settled, the LumaView process RSS was
sampled with `ps`. Process RSS includes SwiftUI/AppKit and decode memory.

| Real 5K windows | LumaView process RSS |
| --- | ---: |
| 1 | 117.5 MiB |
| 4 | 216.1 MiB |
| 8 | 309.0 MiB |

## GPU / display-memory metric

LumaView decodes through ImageIO/AppKit and creates no Metal textures itself.
Its displayed layers are allocated by Core Animation/WindowServer, so the CLI
harness cannot truthfully label RSS as “VRAM”. A three-second Metal System Trace
was captured against the one-window Debug process; this Xcode installation's
command-line exporter returns `Document Missing Template` for that trace, so it
does not expose a trustworthy per-process texture-allocation number. The GPU
baseline is therefore **not available as a numeric value**, rather than being
misreported as zero or as RSS. For a GUI regression run, open 1, 4, and 8 real
5K image windows in Instruments → **Metal System Trace** (or Core Animation)
and capture texture allocation and WindowServer memory beside the RSS numbers
above.
