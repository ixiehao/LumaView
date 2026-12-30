#!/bin/zsh
set -euo pipefail

# One repeatable local gate for contributors and CI. Derived files live in a
# temporary directory so validation never changes a checked-out project.
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$PROJECT_DIR/Scripts/build-common.sh"
TEST_ARCHITECTURE="$(uname -m)"
if [[ "$LUMAVIEW_ARCH" != "universal" && "$LUMAVIEW_ARCH" != "$TEST_ARCHITECTURE" ]]; then
  print -u2 "Native $LUMAVIEW_ARCH validation requires a $LUMAVIEW_ARCH host; current process is $TEST_ARCHITECTURE."
  exit 64
fi
# A translated shell is not evidence of testing on Intel hardware.
if [[ "$(sysctl -in sysctl.proc_translated 2>/dev/null || true)" == "1" ]]; then
  print -u2 "Use a native shell for validation. Rosetta execution is not native Intel verification."
  exit 64
fi
TEST_SCHEME=LumaView
TEST_SELECTION=(-only-testing:LumaViewTests INFOPLIST_KEY_LSUIElement=YES)
case "${LUMAVIEW_TEST_SCOPE:-core}" in
  core) ;;
  all|fullscreen)
    if [[ "${GITHUB_ACTIONS:-}" != true || "${RUNNER_ENVIRONMENT:-}" != github-hosted ]]; then
      print -u2 "Interactive XCTest requires a dedicated GitHub-hosted runner. Use the background core scope on a working Mac."
      exit 64
    fi
    TEST_SCHEME=LumaViewInteractive
    TEST_SELECTION=()
    if [[ "$LUMAVIEW_TEST_SCOPE" == fullscreen ]]; then
      TEST_SELECTION=(-only-testing:LumaViewUITests/LumaViewLaunchTests/testExitingFullScreenRefitsTheImageRotatedWhileFullScreen)
    fi
    ;;
  *) print -u2 "LUMAVIEW_TEST_SCOPE must be core, all, or fullscreen."; exit 64 ;;
esac
STAGE_DIR="$(mktemp -d /tmp/lumaview-validation.XXXXXX)"
DERIVED_DATA="$STAGE_DIR/DerivedData"
# CI keeps its result bundle outside the disposable build directory so a
# failed assertion retains the generated-fixture screenshots and AX hierarchy.
TEST_RESULT_PATH="${LUMAVIEW_TEST_RESULT_PATH:-$STAGE_DIR/Tests.xcresult}"
VALIDATION_BUNDLE_ID='com.lumaview.validation.$(PRODUCT_NAME)'

cleanup() {
  # XCTest registers its temporary app with LaunchServices. Remove that entry
  # before deleting the build so Finder cannot offer a vanished validation app.
  local registration_tool="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
  local app
  for app in "$DERIVED_DATA"/Build/Products/{Debug,Release}/*.app(N); do
    "$registration_tool" -u "$app" >/dev/null 2>&1 || true
  done
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

cd "$PROJECT_DIR"

# Fast offline regression checks for installer output and public download references.
python3 Scripts/test-packaging.py
python3 Scripts/update-downloads.py --check
python3 Scripts/build-website.py --check

# The default hosted unit tests do not drive the desktop. The interactive
# scheme is for explicitly requested verification on dedicated CI runners.
xcodebuild \
  -project LumaView.xcodeproj \
  -scheme "$TEST_SCHEME" \
  -configuration Debug \
  -derivedDataPath "$DERIVED_DATA" \
  -resultBundlePath "$TEST_RESULT_PATH" \
  -destination "platform=macOS,arch=$TEST_ARCHITECTURE" \
  -test-timeouts-enabled YES \
  -default-test-execution-time-allowance 180 \
  -maximum-test-execution-time-allowance 300 \
  "ARCHS=$TEST_ARCHITECTURE" ONLY_ACTIVE_ARCH=YES \
  PRODUCT_BUNDLE_IDENTIFIER="$VALIDATION_BUNDLE_ID" \
  "${TEST_SELECTION[@]}" "${LUMAVIEW_WARNING_SETTINGS[@]}" \
  test CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY="-"

build_release_app "$DERIVED_DATA" \
  PRODUCT_BUNDLE_IDENTIFIER="$VALIDATION_BUNDLE_ID" \
  CODE_SIGNING_ALLOWED=NO

verify_app_architecture "$DERIVED_DATA/Build/Products/Release/LumaView.app"

if [[ "${LUMAVIEW_RUN_STRESS_TEST:-0}" == "1" ]]; then
  STRESS_BINARY="$STAGE_DIR/lumaview-stress"
  swiftc -O -parse-as-library \
    LumaView/Localization.swift \
    LumaView/ImageBrowserStore.swift \
    LumaView/ImagePipeline.swift \
    tools/StressHarness.swift \
    -o "$STRESS_BINARY" \
    -framework AppKit \
    -framework SwiftUI \
    -framework ImageIO \
    -framework UniformTypeIdentifiers

  LUMAVIEW_RENDER_METRICS=1 /usr/bin/time -l "$STRESS_BINARY"
else
  print "Skipping optional 5K stress gate (set LUMAVIEW_RUN_STRESS_TEST=1 to run it)."
fi
