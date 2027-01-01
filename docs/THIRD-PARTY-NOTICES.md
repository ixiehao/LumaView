# Third-party notices

## Tabler Icons Outline

The macOS app uses [Tabler Icons Outline v3.57.0](https://github.com/tabler/tabler-icons/tree/v3.57.0) under the MIT License. The vectors live in `LumaView/Assets.xcassets` and the license is included in the app bundle.

| Context | Upstream icon names |
| --- | --- |
| Previous / next image | `chevron-left`, `chevron-right` |
| Previous / next PDF page | `chevron-up`, `chevron-down` |
| Zoom out / fit image / zoom in | `zoom-out`, `focus-centered`, `zoom-in` |
| Rotate left / right | `rotate-2`, `rotate-clockwise-2` |
| Image information / image placeholder | `info-circle`, `photo` |

The website ships the selected outlines locally in its SVG sprite. See the [website notice](../website/THIRD-PARTY-NOTICES.md).

## LumaView brand assets

`Branding/LumaLogo-RoundedFrame.svg` and `Branding/LumaAppIcon-RoundedFrame.svg`
are original LumaView artwork. Their derived AppIcon and in-app image assets are
distributed under this repository's MIT License.

## DMG build tooling

The release scripts use `dmgbuild` 1.6.7, `ds-store` 1.3.3, and `mac-alias`
2.2.3 under their MIT licenses to create and verify Finder metadata. These are
isolated build-time dependencies in `build/dmg-tools`; they are not bundled,
linked, or run by the distributed LumaView app.

MIT License

Copyright (c) 2020-2026 Paweł Kuna

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
