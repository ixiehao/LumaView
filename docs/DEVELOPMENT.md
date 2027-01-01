# Developing LumaView

[Documentation index](README.md) · [Contributing](docs/CONTRIBUTING.md)

## Repository layout

- `LumaView/` — native application source, image pipeline and localization.
- `LumaView.xcodeproj/` — Xcode project and shared build configuration.
- `Scripts/` — validation, packaging and release scripts; `tools/` — auxiliary QA tools.
- `website/` — public website source; `docs/` — maintainer documentation.

Use macOS and Xcode with the SDK required by the checked-in project. Open `LumaView.xcodeproj` and select the LumaView scheme for interactive development. Check the current deployment target in the project; do not infer it from a local machine's OS.

## Validation

The current source targets macOS 12.0 Monterey on both Intel and Apple Silicon. Information rows and canvas scrolling use Monterey-compatible layout APIs; settings use a native segmented picker and compact aligned rows on all supported versions. Avoid a text-only TabView inside Settings: the scene promotes it to a tall icon toolbar with empty icon slots. The validation script checks both Mach-O slices and `LSMinimumSystemVersion`, in addition to compiling against the deployment target. Compilation on a newer host does not replace a Monterey hardware smoke test. LumaView 1.3.0 targets macOS 12; the older v1.2.9 download requires macOS 13.

Hosted core tests skip document-window creation in Debug builds. They exercise AppKit/model/decoder code without driving mouse or keyboard. UI tests still require the test window to hold macOS focus, even when every query and screenshot is scoped to LumaView; do not run them unexpectedly on a user's active desktop.

From the repository root:

```sh
./Scripts/validate-project.sh
```

The default gate runs background unit tests and verifies a Release build. The normal Xcode scheme also runs the background suite. The separate `LumaViewInteractive` scheme drives the desktop and is reserved for a dedicated test Mac. GitHub Verify can run it explicitly with `test_scope=all` or `test_scope=fullscreen` on GitHub-hosted runners. CI normally runs native background checks for Apple Silicon and Intel.

To append the optional command-line decode, navigation and cache stress harness:

```sh
LUMAVIEW_RUN_STRESS_TEST=1 ./Scripts/validate-project.sh
```

For real AppKit window timing, state and memory, run the [manual 5K window check](PERFORMANCE_BASELINE.md#manual-5k-window-check).

GitHub CI publishes the architecture and result for each job. For assertions, accessibility snapshots or screenshot evidence, rerun validation in a controlled workspace and set `LUMAVIEW_TEST_RESULT_PATH` to a local destination.

Visible rendering shares in-flight work only for the same source fingerprint, page, and size bucket. A rendering slot and its estimated bitmap allowance remain occupied until the underlying decode exits, even if the last consumer cancels. One speculative display-sized request can start when the queue is idle. The small navigation previews use their own utility queue. A system memory warning evicts rendered entries. Critical pressure also pauses prefetch and evicts navigation previews. Existing canvases retain their current frames, and visible decode results can still be delivered without filling either cache. A normal event re-arms neighbour prefetch.

Animated GIF and WebP frames use a serial background decoder capped at 2048 pixels on the longest edge. The static frame uses the normal 5120-pixel ceiling and remains visible when Reduce Motion is enabled.

Canvas zoom reaches 12×. Ordinary decode demand stops increasing at 4× or at the normal 5120-pixel limit. For PNG and JPEG images with at least a 4:1 aspect ratio, use the zoomed image's actual size in backing pixels. A single-frame decode can go up to the original dimensions, with ceilings of 32 Mi pixels and 32,768 pixels on the longest edge. Requests above the normal limit reserve the full extended bitmap allowance in the existing render queue. The window can resize on either axis while the canvas preserves image proportions.

Completed folder indexes can be shared for five seconds when the directory fingerprint is unchanged. Focusing a window or browsing its files can trigger revalidation on a worker. Moving a file to Trash also invalidates that folder's shared index. While the index refreshes, the currently displayed file stays selected.

Run checks proportional to the change. Website-only and documentation-only changes use [website checks](WEBSITE.md) and link review; they do not require rebuilding an installer.

## Manual verification

Follow [QA](QA.md) for browsing, unsupported files, large images, navigation and language changes. Decode/navigation changes need real authorized image samples in addition to synthetic tests. Keep rotation, navigation and asynchronous image results tied to current state; cancellation must not allow an old result to replace a newer selection.

## Localization

The app supports English (`en`), Simplified Chinese (`zh-Hans`), French (`fr`), Russian (`ru`), Spanish (`es`), Japanese (`ja`) and Korean (`ko`). `AppLanguage.menuOrder` is shared by the native language menu and Settings: Follow System comes first, then the seven languages with English first. The existing automatic preference remains the default; it follows the system language preference order and falls back to English.

Help always retains Check for Updates. When an update is available, View Version opens the release page while keeping document windows open. The automatic notice and the manual update dialog offer View Version as their primary action. The manual dialog and Settings offer Download and Quit as a separate action.

The application menu opens the About window. It uses the running bundle's icon and version metadata and links to the website edition for the current app language. Licenses & Acknowledgments reads the root project license and the Tabler Icons license copied into the app bundle. When updating Tabler Icons, update the version in About, the bundled license and the third-party notice together.

Each language needs a real `.lproj/Localizable.strings` resource registered in the Xcode variant group and `knownRegions`. Keep key sets and format placeholders identical, use native language names in the selector, and verify actual toolbar/menu labels in the built app. Core tests also check region matching and repeated menu language changes.

SwiftUI owns command creation, including the full-screen command for AppKit viewer windows. Native menu-title localization follows menu-change notifications; coalesce updates, skip unchanged titles and ignore self-generated notifications. Do not insert persistent commands during localization: SwiftUI can remove them on its next rebuild.

## PDF pages

Left / Right navigate between files. For a multi-page PDF, use the bottom page controls, Up / Down or Page Up / Page Down (Fn-Up / Fn-Down on compact Mac keyboards). Click the page number or choose **Browse → Go to Page…** to open the native page picker. `LumaDocumentWindow.sendEvent` handles physical page-key codes only for its own key window, outside text/control focus, sheets and modal dialogs. Boundary presses are consumed so they do not pan the canvas. The extra controls appear for multi-page PDFs. Printing uses the current page.

Core Graphics reads the page count, crop box and intrinsic rotation on the bounded metadata queue. Page selection belongs to each window and preserves the viewport when moving within a PDF. Every selection advances the generation used to reject stale render, inspector and print results. Render and metadata cache keys include the file fingerprint and zero-based page index; global memory budgets are unchanged. Only page zero may reuse the adjacent-file preview.

Each window also remembers the last-read page of up to 128 PDFs by canonical file URL. Returning to a file restores that page at fit zoom; page records are updated synchronously so a quick file switch cannot lose progress. Only URLs and nonzero page indices are stored, with least-recently-used eviction. This memory disappears with the window; it does not persist across relaunches or retain document bitmaps. If a PDF loses pages, metadata validation clamps the saved index to its last remaining page through the normal selection pipeline.

Render the current page into a bounded bitmap (longest edge at most 5,120 pixels). Apply the crop/rotation transform in page points and scale explicitly into the bitmap: `getDrawingTransform` alone does not enlarge a small page. Use points for PDF dimensions/zoom, pixels for raster images. The existing 128 MiB source-file limit applies. Password-locked PDFs report an unavailable preview; password entry, text selection/search, annotations and full-document printing are outside this viewer's current scope.

Core tests cover distinct page pixels, crop origins, all four intrinsic rotations, cache invalidation, page boundaries, cancellation, malformed/locked files, current-page metadata/print output and independent window state. UI tests cover page buttons/shortcuts, mixed page dimensions, overflow Information, inspector dismissal, zoom, file navigation and single-page behavior. A core bitmap test does not require screen-recording permission.

## Printing

Print one paper-sized page and fit the prepared image once to `NSPrintInfo.imageablePageBounds`, intersected with the physical paper. Preserve the image's aspect ratio and all four edges. Do not add a fixed inset and then use AppKit's fit pagination: that applies a second reduction and produces oversized margins. A printer's non-printable edges and an image/paper aspect-ratio mismatch can still leave white space.

Copy the shared print settings before clearing document margins and resetting the initial scale. The operation owns another copy: read its current paper size and imageable area during pagination/drawing so paper, orientation and printer changes reflow the preview. Expose the system paper-size and orientation controls; use bottom-left page coordinates consistently. Printing keeps the current PDF page and image rotation, with the existing bounded background decode and cancellation checks.

Core tests run the real `NSPrintOperation` Save-to-PDF path without a print panel or physical print job. Rasterized output verifies page count, image extent, centering, paper/orientation changes, small-image enlargement and all four rotations. Color-management can change exact RGB values, so the orientation check uses distinct corner hues rather than requiring byte-identical colors. This does not replace a printer-driver preview or physical-paper check.

## Settings and default applications

Use the macOS 12 `NSWorkspace` content-type APIs to read and set the default application. Stage checkboxes first; only the explicit Apply action writes associations. Handle individual UTTypes, never the generic `public.image` parent. Select Images excludes PDF. Existing LumaView defaults are checked and read-only; Finder's Get Info remains the place to choose another app.

Only allow the running app in `/Applications` or the user's Applications directory to become a default. Compare canonical application URLs rather than bundle IDs: mounted installers and older copies can share the same identifier. Await each request, read back the result, report partial failures and stop after a system consent cancellation. Refresh on returning to Settings without writing anything. Tests inject a fake handler; real LaunchServices/default-app changes require a controlled account and must not silently alter the developer's setup.

The settings render test uses invisible AppKit windows and `NSView.cacheDisplay`, so it neither records the screen nor takes keyboard focus. It captures the entire local frame view, including the titlebar and segmented navigation, in English, Chinese and Russian, in both light and dark appearance. It asserts that no icon toolbar is created. It does not establish native Monterey appearance or user-consent behavior.

## Packaging

Follow [RELEASE.md](RELEASE.md); it distinguishes preview builds from Developer ID–signed, notarized distribution. Do not treat a successful local build as a release authorization.

## Preparing for newer SDKs

Keep one shared Swift implementation for both CPU architectures. Release packaging uses whole-module size optimization and dead-code stripping; architecture-specific installers omit the other Mach-O slice. Native Apple frameworks choose platform implementations at runtime. Do not add CPU-specific caches or unsafe intrinsics without measured evidence.

Complete Swift concurrency checking is enabled in the project and scripts. Use `LUMAVIEW_STRICT_WARNINGS=1` for a compiler-warning gate. Shared cache declarations are justified by lock protection or immutable publication; cancelled work must also reject stale completion by identity. Window close cancels operations immediately, rather than waiting for deallocation.

As of 2026-11-06, this review uses Xcode 27.2 / macOS SDK 27.2. Apple's [SDK requirements](https://developer.apple.com/xcode/system-requirements/) do not list a macOS 28 SDK. This is preparation, not a macOS 28 compatibility claim. When that SDK is available, compile with the strict gate, review deprecations and API availability, and rerun native UI/printing/permission tests on the new OS. Keep the macOS 12 deployment target until a separate compatibility decision is made. Cross-compilation or Rosetta tests do not replace Intel and Monterey hardware validation.
