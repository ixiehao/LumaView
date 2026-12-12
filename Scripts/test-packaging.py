#!/usr/bin/env python3
"""Exercise installer output safety without Xcode, network access or mounting DMGs."""
import os
import json
import plistlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


class PackagingTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="lumaview-package-tests-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        scripts = self.root / "Scripts"
        scripts.mkdir()
        source = Path(__file__).resolve().parent
        shutil.copyfile(source / "create-dmg-layout.sh", scripts / "create-dmg-layout.sh")
        shutil.copyfile(source / "build-common.sh", scripts / "build-common.sh")
        self.script = scripts / "create-dmg-layout.sh"
        self.app = self.root / "Example.app"
        contents = self.app / "Contents"
        (contents / "MacOS").mkdir(parents=True)
        (contents / "MacOS/LumaView").write_bytes(b"synthetic executable")
        resources = contents / "Resources"
        resources.mkdir()
        for notice in ("LICENSE", "Tabler-Icons-LICENSE.txt"):
            (resources / notice).write_text("License fixture")
        self.output = self.root / "output" / "Example.dmg"
        self.output.parent.mkdir()
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.tools = self.root / "build" / "dmg-tools" / "bin"
        self.tools.mkdir(parents=True)
        self.env = dict(os.environ, PATH=str(self.bin) + os.pathsep + os.environ["PATH"])
        self.env.update(LUMAVIEW_ARCH="universal", LUMAVIEW_STRICT_WARNINGS="0")
        self.env["PACKAGING_PYTHON"] = str(self.bin / "chosen-python")
        self.env["PROBE_MARKER"] = str(self.root / "python-used")
        self.env["FINAL_DMG"] = str(self.output)
        self.env["FIXTURE_APP"] = str(self.app)
        self.executable(self.bin / "chosen-python", """
Path(os.environ['PROBE_MARKER']).write_text('chosen')
sys.exit(0)
""")
        self.executable(self.tools / "python3", """
if sys.argv[1:3] == ['-m', 'pip'] or 'version_info' in ' '.join(sys.argv):
    sys.exit(0)
if sys.argv[1] == '-c':
    code = sys.argv[2]
    sys.argv = ['-c'] + sys.argv[3:]
    exec(code)
""")
        self.executable(self.bin / "swift", "Path(sys.argv[-1]).write_bytes(b'background')")
        self.executable(self.tools / "dmgbuild", """
Path(sys.argv[-1]).write_bytes(b'complete installer')
if os.environ.get('RACE_OUTPUT'):
    Path(os.environ['FINAL_DMG']).write_bytes(b'concurrent installer')
sys.exit(1 if os.environ.get('FAIL_BUILD') else 0)
""")
        self.executable(self.bin / "hdiutil", "sys.exit(1 if os.environ.get('FAIL_VERIFY') else 0)")

    def executable(self, path, body):
        path.write_text(f"#!{sys.executable}\nimport os, sys\nfrom pathlib import Path\n" + body)
        path.chmod(0o755)

    def run_layout(self, **environment):
        result = subprocess.run(
            ["/bin/zsh", str(self.script), str(self.app), "output/Example.dmg", "Example"],
            cwd=self.root, env=dict(self.env, **environment), capture_output=True, text=True,
        )
        self.assertEqual(list(self.output.parent.glob(".lumaview-dmg-layout.*")), [])
        return result

    def test_existing_installer_is_preserved_before_invoking_tools(self):
        self.output.write_bytes(b'original installer')
        result = self.run_layout()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.output.read_bytes(), b'original installer')
        self.assertFalse((self.root / "python-used").exists())

    def test_existing_checksum_is_preserved(self):
        checksum = Path(str(self.output) + ".sha256")
        checksum.write_text("original hash")
        self.assertNotEqual(self.run_layout().returncode, 0)
        self.assertFalse(self.output.exists())
        self.assertEqual(checksum.read_text(), "original hash")

    def test_dangling_symlink_is_not_replaced(self):
        self.output.symlink_to(self.root / "missing")
        self.assertNotEqual(self.run_layout().returncode, 0)
        self.assertTrue(self.output.is_symlink())

    def test_requested_python_relative_output_and_success_cleanup(self):
        result = self.run_layout()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / "python-used").read_text(), "chosen")
        self.assertEqual(self.output.read_bytes(), b'complete installer')

    def test_failed_build_never_publishes_partial_image(self):
        self.assertNotEqual(self.run_layout(FAIL_BUILD="1").returncode, 0)
        self.assertFalse(self.output.exists())

    def test_failed_verification_never_publishes_image(self):
        self.assertNotEqual(self.run_layout(FAIL_VERIFY="1").returncode, 0)
        self.assertFalse(self.output.exists())

    def test_concurrent_installer_is_not_overwritten(self):
        self.assertNotEqual(self.run_layout(RACE_OUTPUT="1").returncode, 0)
        self.assertEqual(self.output.read_bytes(), b'concurrent installer')

    def test_package_entry_points_resolve_output_from_callers_directory(self):
        source = Path(__file__).resolve().parent
        self.executable(self.bin / "xcodebuild", """
import plistlib
import json
import shutil
derived = Path(sys.argv[sys.argv.index('-derivedDataPath') + 1])
app = derived / 'Build/Products/Release/LumaView.app/Contents'
shutil.copytree(Path(os.environ['FIXTURE_APP']) / 'Contents', app)
(app / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleShortVersionString': '1.0', 'LSMinimumSystemVersion': '12.0'}))
Path(os.environ['BUILD_ARGS_FILE']).write_text(json.dumps(sys.argv[1:]))
""")
        self.executable(self.bin / "codesign", "sys.exit(0)")
        self.executable(self.bin / "lipo", "print(os.environ['EXPECTED_SLICES'])")
        self.executable(self.bin / "security", "print('1) fake \\\"Developer ID Application: Test\\\"')")
        self.executable(self.bin / "xcrun", "print('minos 12.0') if sys.argv[1] == 'vtool' else None")
        self.executable(self.script, """
Path(os.environ['LAYOUT_DEST_FILE']).write_text(sys.argv[2])
sys.exit(74)  # Stop before any disk-image mounting or publication.
""")
        caller = self.root / "caller"
        caller.mkdir()
        marker = self.root / "destination"
        args_file = self.root / "build-arguments.json"
        for arch, slices, platform in [
            ("universal", "arm64 x86_64", "Mac-Universal"),
            ("arm64", "arm64", "Mac-AppleSilicon"),
            ("x86_64", "x86_64", "Mac-Intel"),
        ]:
            for name, suffix in [("package-dmg.sh", platform), ("release-notarized-dmg.sh", platform + "-Notarized")]:
                with self.subTest(script=name, architecture=arch):
                    script = self.root / "Scripts" / name
                    shutil.copyfile(source / name, script)
                    result = subprocess.run(
                        ["/bin/zsh", str(script)], cwd=caller, capture_output=True, text=True,
                        env=dict(self.env, OUTPUT_DIR="artifacts", LAYOUT_DEST_FILE=str(marker),
                                 BUILD_ARGS_FILE=str(args_file), LUMAVIEW_ARCH=arch, EXPECTED_SLICES=slices,
                                 DEVELOPER_ID_APPLICATION="Developer ID Application: Test", NOTARYTOOL_PROFILE="test"),
                    )
                    self.assertEqual(result.returncode, 74, result.stderr)
                    self.assertEqual(marker.read_text(), str(caller / "artifacts" / f"LumaView-1.0-{suffix}.dmg"))
                    arguments = json.loads(args_file.read_text())
                    self.assertIn("ARCHS=" + slices, arguments)
                    self.assertIn("ONLY_ACTIVE_ARCH=NO", arguments)

    def verify_architecture(self, expected, actual, minimum="12.0", declared_minimum="12.0"):
        contents = self.app / "Contents"
        contents.mkdir(exist_ok=True)
        (contents / "Info.plist").write_bytes(plistlib.dumps({"LSMinimumSystemVersion": declared_minimum}))
        self.executable(self.bin / "lipo", "print(os.environ['ACTUAL_SLICES'])")
        self.executable(self.bin / "xcrun", "print('minos ' + os.environ['BINARY_MINIMUM'])")
        return subprocess.run(
            ["/bin/zsh", "-eu", "-c", 'source "$1"; verify_app_architecture "$2"', "check",
             str(self.root / "Scripts/build-common.sh"), str(self.app)],
            env=dict(self.env, LUMAVIEW_ARCH=expected, ACTUAL_SLICES=actual, BINARY_MINIMUM=minimum),
            capture_output=True, text=True,
        )

    def test_package_must_contain_exactly_the_requested_slices(self):
        for expected, actual, success in [
            ("arm64", "arm64", True), ("x86_64", "x86_64", True),
            ("universal", "x86_64 arm64", True),
            ("arm64", "arm64 x86_64", False), ("x86_64", "arm64", False),
            ("universal", "arm64", False), ("universal", "arm64 x86_64 arm64e", False),
        ]:
            with self.subTest(expected=expected, actual=actual):
                result = self.verify_architecture(expected, actual)
                self.assertEqual(result.returncode == 0, success, result.stderr)

    def test_minimum_os_is_checked_in_both_plist_and_binary(self):
        for binary, declared in [("13.0", "12.0"), ("12.0", "13.0"), ("", "12.0")]:
            with self.subTest(binary=binary, declared=declared):
                result = self.verify_architecture("arm64", "arm64", binary, declared)
                self.assertNotEqual(result.returncode, 0)

    def test_release_verification_rejects_absolute_build_paths(self):
        binary = self.app / "Contents/MacOS/LumaView"
        binary.write_bytes(b"/Users/example/project/objects/LumaView.o")
        result = self.verify_architecture("arm64", "arm64")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("absolute build path", result.stderr)

    def test_release_verification_rejects_missing_licenses(self):
        for notice in ("LICENSE", "Tabler-Icons-LICENSE.txt"):
            with self.subTest(notice=notice):
                license_path = self.app / "Contents/Resources" / notice
                license_path.unlink()
                result = self.verify_architecture("arm64", "arm64")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("missing " + notice, result.stderr)
                license_path.write_text("License fixture")

    def test_unknown_architecture_is_rejected_before_building(self):
        source = Path(__file__).resolve().parent
        marker = self.root / "unexpected-build"
        self.executable(self.bin / "xcodebuild", "Path(os.environ['BUILD_MARKER']).touch()")
        for name in ["package-dmg.sh", "release-notarized-dmg.sh"]:
            script = self.root / "Scripts" / name
            shutil.copyfile(source / name, script)
            result = subprocess.run(["/bin/zsh", str(script)], capture_output=True, text=True,
                                    env=dict(self.env, LUMAVIEW_ARCH="invalid", BUILD_MARKER=str(marker)))
            self.assertEqual(result.returncode, 64, result.stderr)
            self.assertFalse(marker.exists())


if __name__ == "__main__":
    unittest.main()
