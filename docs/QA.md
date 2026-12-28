# LumaView release and QA gate

Run this checklist before creating Apple Silicon (`arm64`), Intel (`x86_64`), or optional universal release DMGs.

- [ ] For the Monterey compatibility build, verify `LSMinimumSystemVersion` and every delivered Mach-O `minos` field are `12.0`. On a real macOS 12 Mac, check launch, opening images/PDFs, page/file navigation, Information, settings, zoom/rotation and printing. Newer-host tests cannot establish old-OS runtime compatibility.

- [ ] `./Scripts/validate-project.sh` passes on the host Mac and verifies the requested Release architecture(s). Validation uses an isolated bundle identifier and unregisters temporary builds from LaunchServices on exit; it does not replace the installed app.
- [ ] For a lifecycle or performance release, run `LUMAVIEW_RUN_STRESS_TEST=1 ./Scripts/validate-project.sh` to collect the synthetic decode, navigation and memory measurements. Follow the manual [5K window check](PERFORMANCE_BASELINE.md#manual-5k-window-check) for AppKit window timing, state and memory.
- [ ] The automated Finder-style opening test passes: a file opened at launch shows before directory indexing completes, and `←` / `→` moves between its natural-order siblings. The router unit test separately covers buffered pre-launch URLs, duplicate filtering, unsupported URLs, and a new open event while the app is already running.
- [ ] Use `⌘O` or the welcome button to select a folder containing `photo 2.png` and `photo 10.png`. The first naturally sorted image appears, and `←` / `→` browse immediate siblings. Check progress on a large folder and feedback for a folder without supported files. Cancel the native picker while viewing an image and verify the current selection and zoom. Confirm `⌘⇧O` still opens multiple selected files in independent windows and a Sketch package still opens as one document.
- [ ] English, Simplified Chinese, French, Russian, Spanish, Japanese, and Korean have been checked in Light and Dark appearance, including menus, settings and toolbar labels. English is first in both language selectors; the stored language survives restart.
- [ ] With an existing error visible, switch languages and verify both the canvas and bottom status/VoiceOver text update. Also check empty-folder and print feedback; changing language must not require repeating the failed operation.
- [ ] Minimize an image window, then restore it from the Window menu. The suspended canvas must not report a decode failure, and the same image must return at its previous angle and zoom.
- [ ] Open **LumaView → Settings…** (`⌘,`) and confirm the window is not blank: it must contain the appearance picker, language picker, installed-version text, and **Check for Updates…** button. This is a manual check because macOS exposes the app-level Settings command unreliably to XCTest across host versions.
- [ ] Check `⌘Q` from a document, Settings, the information popover and after closing the last window with `⌘W`. Verify `⌘O`, `⌘⇧O`, `⌘+` / `⌘=` / `⌘-`, `⌘0`, rotation, `⌘I`, `⌃⌘I`, `⌃⌘F`, `⌘⇧R`, `⌘P`, file/page navigation and Delete in the owning window. Standard text shortcuts must still work in editors and dialogs.
- [ ] With a lower-version isolated app and a newer stable release available, choose **Help → Check for Updates…**. Click **View Version** and verify the official release page opens while the app keeps its document windows, selected files and PDF pages. **Check for Updates…** remains available. In a separate run, confirm **Go to Download and Quit** exits only after opening the release page successfully. Check the manual result when no update is available and after a network failure.
- [ ] On Monterey, switch between General and Default Applications; check light/dark appearance, long translations, window sizing and every format row. From a controlled test account, install the app into Applications, select only JPEG and PNG, apply and confirm Finder uses that installed copy. Verify unselected formats remain unchanged, system cancellation stops the batch, partial failures stay selected and external changes refresh. Do not run association-changing tests on the user's normal account without authorization; restore the controlled account's original choices afterwards. A mounted installer must show the installation hint and disable Apply.
- [ ] On Monterey, focus a multi-page PDF and use bare Up / Down and Fn-Up / Fn-Down, including holding a key and reaching each boundary. No image pan should occur; Left / Right must still switch files. Settings, text fields and modal sheets must retain their normal keyboard behavior and must not turn pages in a background document.
- [ ] Folder scan, previous/next, zoom, fit, rotation, print, Finder reveal, drag-and-drop, and unsupported-file feedback have been checked manually. For print, use a non-sensitive image, open `⌘P`, verify the standard macOS panel, then cancel or save to a disposable PDF. For drag-and-drop, use a real Finder drag rather than a synthetic provider.
- [ ] In the print panel, switch paper sizes, portrait/landscape and available printers. The whole image must fill the printable area along at least one axis, stay centered and remain on one page; do not expect borderless output from a printer/paper mode that cannot provide it. Check a small image, all four rotations and the current PDF page. Core tests separately inspect actual Save-to-PDF output without sending a physical print job.
- [ ] Open **Image Information** with `⌘I`, the Image menu and the toolbar. Repeat at a width where the toolbar item moves into overflow. Check EXIF and ordinary file details on a photo with EXIF and a PNG without it. The image and zoom should stay in place. With two document windows, the inspector should always describe the focused window's selection.
- [ ] Open a multi-page PDF with landscape and portrait pages. Use the bottom Tabler page controls, Up / Down and Page Up / Page Down; confirm first/last boundaries, page count, actual page pixels, zoom readout and page-shaped windows. Left / Right must still navigate files. Open Information from the narrow-window overflow menu, then turn a page: the old inspector must close and reopening must show the new page number and dimensions in points. Check current-page print output and PDF rotation/fit. Single-page PDFs must not show extra page controls.
- [ ] In a multi-page PDF, click the page number and jump to a distant page. Repeat with **Browse → Go to Page…** and check the first and last pages, invalid input and Cancel. Verify the dialog keeps keystrokes in its page field. Confirm a successful jump updates the canvas and the page number, and that switching files and returning restores the chosen page. A single-page PDF or an image must not offer a page jump.
- [ ] Read a later PDF page, switch to the next file, then return: the same page must reopen at fit zoom. Repeat with two PDFs, including identical filenames in different folders and two independent windows. If pages are removed externally, returning must clamp to the last remaining page rather than showing an invalid page.
- [ ] Rotate a non-square image through 0° / 90° / 180° / 270° using both toolbar and keyboard. Check actual pixel orientation and canvas edges, then rotate in full screen and exit. The automated regression uses four colored quadrants, not only accessible angle labels.
- [ ] Open an image with EXIF orientation, an explicitly selected hidden image, and a Sketch directory package. Confirm display dimensions, selection, and parent-folder navigation remain correct. Sketch process tests cover output limits, timeout, cancellation, launch failure, and nonzero exit.
- [ ] Open an explicitly readable image whose parent directory cannot be listed. Keep the image visible and show the directory error in both the status overlay and accessibility label. A later successful decode must not clear the warning. Restoring directory access and reopening must restore sibling navigation. Core tests exercise missing paths, non-directory paths, and permission denial/recovery.
- [ ] Rapidly browse while an information request is pending, then open the inspector again. It must show only the selected image. Settings/About must not route image commands to a background document; `⌘O` must work after closing the last document window.
- [ ] With VoiceOver enabled, verify the hidden visual titlebar still announces the current document window title, the canvas announces its image name / zoom / rotation, and every toolbar button has a localized label.
- [ ] Check a valid supported format and an intentionally corrupt file with an accepted extension; the latter must show a preview error rather than a blank welcome window.
- [ ] A large image and a non-private `.sketch` document preview correctly.
- [ ] Open a long PNG, such as a 1248 × 21902 screenshot. Zoom in, drag the window's side edge horizontally and scroll vertically. The width changes independently of the height, and text or fine details stay sharp at the selected zoom. Rotate the image and repeat the resize and pan with a horizontal viewport.
- [ ] `LICENSE`, `THIRD-PARTY-NOTICES.md`, `PRIVACY.md`, `SECURITY.md`, and `CHANGELOG.md` describe the shipped build accurately.
- [ ] Marketing version, build number, annotated Git tag, release notes, DMG filename, and SHA-256 agree.
- [ ] Each internal QA DMG installs on its intended hardware and its contained executable reports exactly the requested architecture(s) with `lipo -archs`.
- [ ] On an Intel Mac, open a supported image and verify previous/next, zoom, rotation, print, quit, and reopen. Cross-compilation and `lipo` validation do not replace this hardware smoke check.
- [ ] Before public distribution: Developer ID signature, notarization, stapling, Gatekeeper assessment, and a clean-machine install all pass.

A single-architecture package must contain exactly its named slice. A universal package must contain both `arm64` and `x86_64`; a missing or extra slice fails packaging. Validate each delivered architecture independently.

## Camera shutter counts

Open the original RAW file, press **⌘I**, and compare its displayed count with the
camera's MakerNote or timed metadata. The Nikon path uses Image I/O. The Sony and
Canon paths read bounded metadata blocks only after the inspector is opened.

| Camera | Verified file type | Original sample IDs and values |
| --- | --- | --- |
| Canon EOS R5 | CR3 | 4696 → 2,223, 4698 → 2,193 |
| Canon EOS R6 | CR3 | 4659 → 397, 4660 → 331 |
| Canon EOS R7 | CR3 | 5633 → 155, 5634 → 157 |
| Canon EOS R10 | CR3 | 5871 → 149, 5907 → 234 |
| Sony α7 III | ARW | 2414 → 10, 2415 → 11 |
| Sony α7 IV | ARW | 6931 → 16,906, 6936 → 16,911 |
| Sony α6700 | ARW | 6735 → 3, 6736 → 2 (mechanical actuations) |

The samples are CC0 originals from [raw.pixls.us](https://raw.pixls.us/), selected
by ID and verified against the archive's SHA-256. Tests compare the app's
read-only result with each camera's decoded count. No original files or
additional runtime tools are included in the repository or app.

Canon is limited to verified single-sample CR3 metadata layouts. EOS R7 and R10
counts above 65,534 are hidden until the upper bytes can be verified. Sony is
limited to the three validated ARW MakerNote layouts. A Canon EOS 5D Mark IV
CR2 (981), a Fujifilm X-T5 RAF (6123), unsupported layouts, and truncated metadata
leave the row hidden. Fujifilm's `ImageCount` can reset on a firmware update.
The standard EXIF fields remain available independently of shutter count support.

## Visual automation

The rotation pixel test captures only the validation app's canvas through
`XCUIElement.screenshot().pngRepresentation`. It checks four colored quadrants
near both side edges and verifies that the captured dimensions match the canvas
aspect ratio. Capture failure is a test failure, not a skip; there is no desktop
capture fallback. The test uses generated fixtures and requires the isolated
validation app to own foreground focus.

Use XCTest's screenshot service instead of launching a second `screencapture`
process from the runner. The latter adds a separate Screen Recording permission
and ad-hoc-signature lifecycle that can fail even when XCTest itself can capture
the target element. Do not modify the privacy database or silently enable system
permissions to work around a failed capture.

Window screenshots carry the display's ICC profile. Convert the entire bitmap
to sRGB before sampling channels, and use distinct, moderately saturated test
colors to avoid gamut clipping. Keep the pixel and aspect-ratio tolerances fixed.
The rotation test attaches only its cropped canvas images to the result bundle.

Use the ABC input source when running XCTest's literal `[` / `]` key events.
On the validated host, the same test binary failed to deliver Command-[ with
Simplified Chinese Pinyin selected and passed with ABC; the actual app shortcuts
worked with Pinyin during the separate native UI check. This is a test-input
limitation, not evidence that the app requires English input. Get permission
before changing the user's input source, and restore it after the run.

Native UI tests need the document window to own keyboard focus. Activation alone
can leave another panel or application intercepting input on a multi-display
desktop. Open/print panel controls must be queried inside their panel; a global
`Cancel` query can match the Touch Bar instead. Full-screen tests enter through
the native window control and exit through the View menu. Before clicking Exit
Full Screen, reveal the auto-hidden menu bar by hovering the top edge of its
resolved frame (its centre can hit the underlying toolbar on macOS 15),
then wait for the command to become enabled and hittable: screen-sized geometry
alone does not establish that the AppKit transition has finished. Use the menu
item's semantic `click()` so XCTest performs its native menu-selection path;
a raw coordinate click can leave menu tracking active on macOS 15 without
invoking the command. Verify Control-Command-F separately in the
running app; menu navigation is not evidence that keyboard delivery succeeded.
Measure the union of the AX window and its toolbar, since macOS can expose them
as separate frames. A display with a camera cutout can reserve its safe area
in full screen; use `NSScreen.safeAreaInsets` as well as the full screen bounds,
not an arbitrary height tolerance or the Dock-excluding `visibleFrame`.
Verify the rotated image's aspect ratio after exiting.

For a focused native-runner diagnosis, dispatch Verify with `test_scope=fullscreen`.
The interactive run uses a dedicated hosted runner. Pull requests and main pushes run background tests by default. The offscreen toolbar test covers rotation and overflow-menu command validation at a narrow width.

## LaunchServices coverage boundary

XCTest can launch the app with an explicit file URL, but it cannot reliably
make Finder/LaunchServices deliver a second system-level Open event to an
already-running app on every CI host. `ExternalDocumentOpenRouter` is therefore
unit-tested as the shared routing layer used by `application(_:open:)`,
`application(_:openFiles:)`, and `application(_:openFile:)`. Before release,
perform the manual Finder check: leave LumaView running, double-click a second
supported image in Finder, and confirm it opens in its own non-blank window
without changing the first window's image or creating a welcome window.
