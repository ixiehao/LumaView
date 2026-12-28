# LumaView release procedure

Current builds target **Intel and Apple Silicon Macs** on macOS 12+. The older v1.2.9 installer requires macOS 13+. New builds support separate `arm64` and `x86_64` installers, with an optional Universal installer. Existing published Universal downloads remain unchanged. Complete the Monterey hardware check before describing the minimum as verified.

There are two deliberately distinct paths:

- **Transparent public preview (legacy distribution path):** an
  DMG containing the ad-hoc-signed app plus its SHA-256 file, with the Release and README clearly
  saying that it is not Apple-notarized and explaining the one-time Gatekeeper
  recovery action. This is useful for early open-source testing, but must never
  be presented as a notarized stable release.
- **Formal stable release (current distribution path):** re-sign the exact final app and DMG
  with Developer ID, notarize the final DMG, staple its ticket, validate
  Gatekeeper, and publish its checksum.

## Internal QA package

```sh
LUMAVIEW_ARCH=arm64 ./Scripts/package-dmg.sh
LUMAVIEW_ARCH=x86_64 ./Scripts/package-dmg.sh
```

This produces `dist/LumaView-<version>-Mac-AppleSilicon.dmg` and
`dist/LumaView-<version>-Mac-Intel.dmg`, each with its `.sha256` file.
Use `LUMAVIEW_ARCH=universal` for `LumaView-<version>-Mac-Universal.dmg`. This
is the default when the variable is omitted. The
installer has an original LumaView background, clear drag-to-install guidance,
and only `LumaView.app` plus an `Applications` shortcut. The script writes its
Finder presentation deterministically (window, icon locations and image alias),
then validates it after mounting the compressed DMG. It verifies the app
signature, checksum, architecture, bundled licenses and absence of absolute build paths. Build-only Python dependencies are held
in `build/dmg-tools` and are never included in the app. This package will not
satisfy Gatekeeper on a clean Mac by itself. It can stay internal, or may be
published only through the transparent preview procedure below.

See [INSTALLER-BUILD.md](INSTALLER-BUILD.md) for the installer-artwork and
Finder-layout guarantees.

## Transparent public preview

Use this only when the project owner explicitly chooses a public preview before
Developer ID/notarization is available. Run the full test and packaging gate
from a clean `main` checkout, then upload both generated installers and their checksums to
the matching GitHub Release:

- `LumaView-<version>-Mac-AppleSilicon.dmg` and its `.sha256` file
- `LumaView-<version>-Mac-Intel.dmg` and its `.sha256` file

Optionally include `LumaView-<version>-Mac-Universal.dmg` and its checksum for users
who need one installer for both architectures. Update website and README download
choices only when those artifacts are actually released, and label Apple Silicon
and Intel explicitly.

Keep public release notes concise, in English, Simplified Chinese and Japanese: describe the main features and fixes. Keep installation and distribution details in the linked README and this guide; do not duplicate a signing-status section in release notes. Verify the following before publication:

1. macOS 12+ on both **Intel and Apple Silicon** Macs; each package contains exactly its advertised architecture (both slices for Universal). Confirm the current DMG background, website/README compatibility text and social-preview generator match the version being released; do not advertise the new minimum for an older installer.
2. Verify the app inside the final DMG with `codesign --verify --deep --strict
   --verbose=2`. The app uses ad-hoc signing and is distributed without Apple
   notarization.
3. If macOS cannot verify the developer: copy the app to Applications and try
   opening it once. On macOS 12, use **System Preferences → Security & Privacy
   → General → Open Anyway**; on macOS 13+, use **System Settings → Privacy &
   Security → Open Anyway**. Authenticate and confirm **Open** as prompted.
   Keep the localized README opening instructions in sync; message wording
   varies by OS, and damaged-app or malware alerts need separate investigation.
   Never ask users to disable system-wide security.
4. The SHA-256 file is attached and matches the DMG. The source commit and
   annotated `vX.Y.Z` tag identify the build.

Publish the approved preview as a regular public GitHub Release so the app's
update check can see it. Download the public DMGs and `.sha256` files and
verify the hashes. Then update the three READMEs and seven-language website,
regenerate the site, and check the deployed links and the GitHub latest
release page and API.

Keep existing assets at their published URLs and filenames. Do not replace a released preview DMG
without a clearly recorded packaging correction; when formal signing becomes
available, publish a new version rather than rewriting the old artifact.

## Public notarized release

Prerequisites:

- Apple Developer Program membership and a `Developer ID Application` certificate in Keychain.
- A Keychain profile configured for `xcrun notarytool` using an Apple Account app-specific password or an App Store Connect API key.
- No certificate, private key, API key, app-specific password, or profile committed to this repository.

```sh
export DEVELOPER_ID_APPLICATION='Developer ID Application: Your Name (TEAMID)'
export NOTARYTOOL_PROFILE='your-notary-profile'
LUMAVIEW_ARCH=arm64 ./Scripts/release-notarized-dmg.sh
LUMAVIEW_ARCH=x86_64 ./Scripts/release-notarized-dmg.sh
```

The script signs the app with hardened runtime and a secure timestamp, signs the DMG with Developer ID and a secure timestamp, verifies the dSYM UUIDs, submits the exact signed DMG, staples it after acceptance, runs `spctl` Gatekeeper assessment, re-mounts the final image, verifies the contained app and Applications shortcut, and writes a matching SHA-256 file. Keep the matching dSYM in the local `Symbols/` directory for crash symbolication. Do not rebuild or modify the bundle after submission.

It preflights the exact Developer ID identity and the named Keychain
`notarytool` profile before building anything. A missing identity or profile is
a release blocker; the script never falls back to an ad-hoc signature.

Before publishing, test the resulting DMG on clean Intel and Apple Silicon Macs with Gatekeeper enabled and retain the notarization submission ID and validation record privately.

## Auditable source identity

The repository must have an initial reviewable commit before any public build.
For every public release, build from a clean checkout of one commit and attach
an annotated tag to that exact commit; do not create the commit or tag from a
packaging script.

```sh
git status --short                 # must be empty before the release build
git log --oneline -1               # record the source commit SHA
git tag -a vX.Y.Z -m 'LumaView X.Y.Z'
git show --no-patch --format=fuller vX.Y.Z
git verify-tag vX.Y.Z              # when the release team uses signed tags
```

Record the source commit SHA, annotated-tag object ID, DMG SHA-256, notarization
submission ID, and Gatekeeper assessment alongside the release notes. This is a
procedure for an authorized release operator; it intentionally does not create
a commit, tag, signing identity, or notarization credential on their behalf.

## Update feed

LumaView uses a lightweight update check: it reads only the
latest public GitHub release metadata at most once every 12 hours, including
across app launches. Before the first public release, create the repository at the configured
slug or update `LumaViewProjectLinks.repositorySlug` in
`LumaView/UpdateChecker.swift`. The expected release link is strictly limited
to that repository's HTTPS `/releases/` path, and draft or prerelease tags are
ignored. The release tag must be `vX.Y.Z`, with `X.Y.Z` equal to the packaged app’s
`MARKETING_VERSION`. Both must be newer than the previous public release;
incrementing only the build number does not trigger an update notification.
