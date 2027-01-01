# LumaView

<p align="center"><img src="docs/promotion/lumaview-overview-en.webp" width="790" alt="LumaView — Browse images in multiple windows, inspect EXIF data and read PDFs."></p>

**A lightweight native image viewer for macOS.**

Open an image or folder and browse with the arrow keys. Everyday controls stay
close at hand.

**LumaView 2.0.1** — [Apple Silicon DMG](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-AppleSilicon-Notarized.dmg) · [Intel DMG](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-Intel-Notarized.dmg) · [Website](https://ixiehao.github.io/LumaView/) · [简体中文](docs/i18n/README.zh-CN.md) · [日本語](docs/i18n/README.ja.md) · [Changelog](docs/CHANGELOG.md)

macOS 12+ · Separate Apple Silicon and Intel installers · ~2 MB each

Apple menu → **About This Mac**: choose Apple Silicon for an M-series chip, or Intel for an Intel processor.

## LumaView & LumaxView

LumaView brings together Luma, the brightness information in digital images, and View, the act of looking and appreciating. LumaxView carries this idea forward, with X symbolizing exploration, extension and endless possibilities. LumaView is our original open-source brand for GitHub downloads, and LumaxView is our brand for the Mac App Store edition. They share one core codebase and the same goal: a lightweight, fluid and elegant image viewing experience for every Mac user.

*See the light. Explore beyond.*

[Discover the LumaxView brand](https://github.com/ixiehao/LumaxView)

## LumaView in use

| Open a file | Browse its folder |
| --- | --- |
| ![LumaView native welcome screen with a button to open a file or folder](website/assets/lumaview-welcome.webp) | ![LumaView browsing images with folder position and previous-next controls](website/assets/lumaview-browse.webp) |

## Highlights

- **Browse folders** — open from Finder, choose a file or folder, or drag it in; use `←` / `→` for the previous and next image.
- **See the details** — fit, zoom, pan, rotate, print and inspect embedded EXIF information.
- **Play and read** — play animated GIF and WebP; use `↑` / `↓` to turn PDF pages and keep your reading position.
- **Compare images** — open separate windows, each with its own zoom and browsing position.
- **Built for the Mac** — native SwiftUI, seven languages, Light / Dark / System appearance, and default-app settings.

## Supported formats

- **Images:** JPEG (`.jpg`, `.jpeg`), PNG, HEIC / HEIF, GIF, WebP, TIFF (`.tif`, `.tiff`), BMP, ICO, ICNS and JPEG 2000 (`.jp2`, `.j2k`). Animated GIF and WebP can play.
- **Camera RAW:** `.raw`, DNG, CR2, NEF, ARW, ORF, RW2 and other formats supported by macOS.
- **Documents:** multi-page PDF and the embedded preview of a Sketch (`.sketch`) document.
- **System-dependent:** AVIF and JPEG XL (`.jxl`), as well as other image formats recognized by macOS.

Decoding depends on the macOS version, installed codecs and the individual file. Recognizing a file extension does not guarantee that every file can be opened. Sketch displays its preview, not editable layers.

## Install

1. Download the DMG for [Apple Silicon](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-AppleSilicon-Notarized.dmg) or [Intel](https://github.com/ixiehao/LumaView/releases/download/v2.0.1/LumaView-2.0.1-Mac-Intel-Notarized.dmg).
2. Open it and drag **LumaView.app** to **Applications**.
3. Open LumaView from Applications. To open an image directly, Control-click it in Finder and choose **Open With → LumaView**.

Use **Help → Check for Updates…** to check manually. When a new version is available, **View Version** opens the release page and keeps your windows open. Quit with `⌘Q` before replacing the app, or use **Go to Download and Quit** from the update dialog.

### Signing and first launch

The LumaView 2.0.1 installers for Apple Silicon and Intel are signed with Developer ID and notarized by Apple. When macOS asks you to confirm opening a downloaded app, select **Open**.

If macOS reports that the developer cannot be verified or that the app is damaged, download the current installer again from [GitHub Releases](https://github.com/ixiehao/LumaView/releases/latest) or [report the issue](https://github.com/ixiehao/LumaView/issues). See [Apple's opening instructions](https://support.apple.com/en-us/102445). For the earlier ad-hoc-signed releases, see the [1.3.13 installation guide](https://github.com/ixiehao/LumaView/blob/v1.3.13/README.md#if-macos-blocks-the-first-launch).

### Make LumaView the default image viewer

In Finder, select an image → press `⌘I` → choose **LumaView** under **Open with** → click **Change All…**.

The DMG is only the installer. Removing it never removes LumaView or your images; to uninstall later, move `LumaView.app` from Applications to Trash.

## Shortcuts

| Action | Shortcut |
| --- | --- |
| Quit LumaView | `⌘ Q` |
| Close current window | `⌘ W` |
| Settings | `⌘ ,` |
| Open file or folder | `⌘ O` |
| Open files in new windows | `⌘ ⇧ O` |
| Previous / next PDF page | `↑` / `↓` or `Page Up` / `Page Down` |
| Show image information | `⌘ I` |
| Keep file information visible | `⌃ ⌘ I` |
| Toggle full screen | `⌃ ⌘ F` |
| Previous / next image | `←` / `→` |
| Zoom in / out | `⌘ +` (or `⌘ =`) / `⌘ -` |
| Fit image | `⌘ 0` |
| Rotate left / right | `⌘ [` / `⌘ ]` |
| Reveal in Finder | `⌘ ⇧ R` |
| Print current image | `⌘ P` |
| Move current file to Trash | `Delete` (confirmation on first use) |

In a multi-page PDF, click the page number or choose **Browse → Go to Page…**.

## Build from source

Use the macOS/Xcode toolchain described in the [development guide](docs/DEVELOPMENT.md). The built app runs on macOS 12 or later, on both Apple Silicon and Intel Macs.

```sh
open LumaView.xcodeproj
# Select the LumaView scheme, then press ⌘R.
```

Before opening a pull request, run:

```sh
./Scripts/validate-project.sh
```

Release packaging, manual QA, and performance baselines are documented in
[Release guide](docs/RELEASE.md), [QA guide](docs/QA.md), and
[Performance baseline](docs/PERFORMANCE_BASELINE.md).

## Feedback and contribution

Found a problem or have an idea? Use the structured [bug report](https://github.com/ixiehao/LumaView/issues/new?template=bug_report.yml) or [feature request](https://github.com/ixiehao/LumaView/issues/new?template=feature_request.yml) form. See [Contributing](docs/CONTRIBUTING.md) for development expectations, [Privacy](docs/PRIVACY.md) for local-data behavior, and [Security](docs/SECURITY.md) for responsible disclosure.

LumaView is available under the [MIT License](LICENSE). Tabler icon attribution is listed in [THIRD-PARTY-NOTICES.md](docs/THIRD-PARTY-NOTICES.md).

## Development documentation

[Documentation index](docs/README.md) · [Development and validation](docs/DEVELOPMENT.md) · [Website maintenance](docs/WEBSITE.md).

The official website source lives in `website/`; `docs/` is reserved for maintainer documentation.
