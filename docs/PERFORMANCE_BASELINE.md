# Performance baseline

The optional stress harness uses generated 5K images and a synthetic PDF. It measures decode scheduling, navigation, and process RSS for simulated document windows. Run it on a native host and compare measurements taken with the same architecture, OS, fixture, and cache state.

```sh
LUMAVIEW_TEST_SCOPE=core LUMAVIEW_RUN_STRESS_TEST=1 ./Scripts/validate-project.sh
```

Synthetic long-image verification on Apple Silicon with macOS 27.2.1 in December 2026 covered PNGs up to 1,920 × 100,000 and JPEGs up to 900 × 48,000. The highest-demand renders preserved all checkerboard bands and stayed within a 32 Mi pixel output limit. A four-window equivalent retained the latest frames after cancelling superseded requests. These render tests measure the coordinator and ImageIO workload. They do not measure display latency or WindowServer memory.

## Manual 5K window check

Use distinct copies of a synthetic 5120 × 2880 fixture. In an isolated build, open groups of 1, 4, and 8 windows with `⌘⇧O`. Time the first visible canvas and the point when all canvases are visible. Sample the app process RSS after each group settles. Navigate and rotate images in individual windows and confirm that the others retain their state.

Use Instruments for Core Animation or WindowServer measurements. Process RSS measures application memory, including decode buffers.

[QA checklist](QA.md)
