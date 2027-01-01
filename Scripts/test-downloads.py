#!/usr/bin/env python3
"""Offline regression fixtures for release-reference maintenance."""
import json
from pathlib import Path
import runpy
import unittest

script = runpy.run_path(str(Path(__file__).with_name('update-downloads.py')))
inspect_sources = script['inspect_sources']
update_sources = script['update_sources']
PREFIX = script['DOWNLOAD_PREFIX']
CURRENT = '2.0.1'
PREVIEW = '1.3.13'


def url(version, arch, notarized=True):
    suffix = '-Notarized' if notarized else ''
    return f'{PREFIX}v{version}/LumaView-{version}-Mac-{arch}{suffix}.dmg'


def fixture(split=False, notarized=True):
    apple = url(PREVIEW if split else CURRENT, 'AppleSilicon', notarized and not split)
    intel = url(CURRENT, 'Intel', notarized)
    links = f'[Apple Silicon]({apple}) [Intel]({intel})'
    signing = f'LumaView {CURRENT} uses Developer ID.' if notarized else 'Ad-hoc signing.'
    sources = {
        name: f'**LumaView {CURRENT}** — {links}\n\n1. Download {links}\n\n'
              f'{signing}\n\n[Preview guide](https://github.com/ixiehao/LumaView/blob/v{PREVIEW}/README.md)\n'
        for name in script['READMES']
    }
    schema = {'softwareVersion': CURRENT, 'downloadUrl': [intel] if split else [apple, intel]}
    sources[script['HTML']] = (
        f'<script id="software-schema">\n{json.dumps(schema, indent=2)}\n</script>\n'
        f'<a href="{apple}" data-i18n-aria="downloadAppleSiliconLabel">Apple Silicon</a>\n'
        f'<a href="{intel}" data-i18n-aria="downloadIntelLabel">Intel</a>\n'
    )
    if split:
        signing += f' Apple Silicon {PREVIEW} is an earlier preview.'
    sources[script['CONTENT']] = json.dumps({
        lang: {'downloadButton': f'Download v{CURRENT}', 'installSigning': signing,
               'compatibility': 'macOS 12+', 'downloadNote': 'Download installer',
               'downloadAppleSiliconLabel': 'Apple Silicon', 'downloadIntelLabel': 'Intel'}
        for lang in sorted(script['LANGUAGES'])
    }, indent=2) + '\n'
    return sources


class DownloadsTests(unittest.TestCase):
    def test_normal_update_and_idempotence(self):
        sources = fixture()
        updated = update_sources(sources, '2.0.2')
        version, _, content = inspect_sources(updated)
        self.assertEqual(version, '2.0.2')
        self.assertTrue(all('2.0.2' in copy['installSigning'] for copy in content.values()))
        self.assertIn(f'/blob/v{PREVIEW}/', updated['README.md'])
        self.assertEqual(update_sources(updated, '2.0.2'), updated)
        self.assertEqual(inspect_sources(sources)[0], CURRENT)

    def test_preview_keeps_asset_names(self):
        updated = update_sources(fixture(notarized=False), '2.0.2')
        self.assertNotIn('-Notarized', updated[script['HTML']])
        self.assertIn(url('2.0.2', 'AppleSilicon', False), updated['README.md'])

    def test_staggered_release_checks_but_does_not_auto_advance(self):
        source = fixture(split=True)
        self.assertEqual(inspect_sources(source)[0], CURRENT)
        with self.assertRaisesRegex(ValueError, 'different versions or signing states'):
            update_sources(source, '2.0.2')

    def test_downgrade_and_invalid_version(self):
        for version in ('1.9.9', '2.00.2', '2.0.2-beta'):
            with self.subTest(version=version), self.assertRaises(ValueError):
                update_sources(fixture(), version)

    def test_wrong_readme_architecture(self):
        source = fixture()
        source['docs/i18n/README.ja.md'] = source['docs/i18n/README.ja.md'].replace(url(CURRENT, 'Intel'), url(CURRENT, 'AppleSilicon'))
        with self.assertRaisesRegex(ValueError, 'download links differ'):
            inspect_sources(source)

    def test_wrong_asset_tag(self):
        source = fixture()
        source[script['HTML']] = source[script['HTML']].replace(f'v{CURRENT}/', 'v2.0.0/')
        with self.assertRaisesRegex(ValueError, 'Invalid .* download URL'):
            inspect_sources(source)

    def test_stale_locale_version_and_signing(self):
        for field in ('downloadButton', 'installSigning'):
            source = fixture()
            content = json.loads(source[script['CONTENT']])
            content['ko'][field] = content['ko'][field].replace(CURRENT, '2.0.0')
            source[script['CONTENT']] = json.dumps(content)
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, 'ko:'):
                inspect_sources(source)

    def test_missing_schema_download(self):
        source = fixture()
        source[script['HTML']] = source[script['HTML']].replace(f'"{url(CURRENT, "Intel")}"\n', '"other"\n', 1)
        with self.assertRaisesRegex(ValueError, 'Structured data'):
            inspect_sources(source)


if __name__ == '__main__':
    unittest.main()
