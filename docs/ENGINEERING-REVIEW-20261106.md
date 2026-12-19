# LumaView engineering review · 2026-11-06

The review covered render cancellation, cache invalidation, native window commands, strict Swift concurrency and packaging for Apple Silicon and Intel. The test data was generated for this review.

Strict core tests passed on Apple Silicon and under Rosetta. Both package architectures and the macOS 12 minimum were verified. Manual window checks covered rotation, fit, PDF paging and the image information popover. Part of the automated full-screen suite remained blocked. Native Intel, Monterey and physical printing were outside the completed checks.

[QA checklist](QA.md) · [Release procedure](RELEASE.md)
