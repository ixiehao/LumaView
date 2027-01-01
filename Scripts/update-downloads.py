#!/usr/bin/env python3
"""Synchronize the public download references for an already published release."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent.parent
READMES = ('README.md', 'docs/i18n/README.zh-CN.md', 'docs/i18n/README.ja.md')
CONTENT = 'website/content.json'
HTML = 'website/index.html'
LANGUAGES = {'en', 'zh', 'fr', 'ru', 'es', 'ja', 'ko'}
ARCHITECTURES = {'AppleSilicon': 'downloadAppleSiliconLabel', 'Intel': 'downloadIntelLabel'}
RELEASE_COPY = ('downloadButton', 'compatibility', 'downloadNote', 'downloadAppleSiliconLabel', 'downloadIntelLabel', 'installSigning')
VERSION = r'(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)'
DOWNLOAD_PREFIX = 'https://github.com/ixiehao/LumaView/releases/download/'
DOWNLOAD_URL = re.compile(
    re.escape(DOWNLOAD_PREFIX) + rf'v(?P<version>{VERSION})/LumaView-(?P=version)'
    r'-Mac-(?P<arch>AppleSilicon|Intel)(?P<signing>-Notarized)?\.dmg'
)
SCHEMA = re.compile(r'<script id="software-schema"[^>]*>(.*?)</script>', re.S)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def version_tuple(version):
    require(isinstance(version, str) and re.fullmatch(VERSION, version), 'Expected version X.Y.Z.')
    return tuple(map(int, version.split('.')))


def read_sources(root):
    return {name: (root / name).read_text(encoding='utf-8') for name in (*READMES, CONTENT, HTML)}


def inspect_sources(sources):
    html = sources[HTML]
    match = SCHEMA.search(html)
    require(match, 'Missing software-schema in website/index.html.')
    schema = json.loads(match[1])
    version = schema['softwareVersion']
    version_tuple(version)
    downloads = {}
    for arch, label in ARCHITECTURES.items():
        anchors = re.findall(r'<a\b[^>]*\bdata-i18n-aria="' + label + r'"[^>]*>', html)
        require(len(anchors) == 1, f'Expected one {arch} download button.')
        href = re.search(r'\bhref="([^"]+)"', anchors[0])
        url = href[1] if href else ''
        asset = DOWNLOAD_URL.fullmatch(url)
        require(asset and asset['arch'] == arch, f'Invalid {arch} download URL: {url}')
        require(version_tuple(asset['version']) <= version_tuple(version), f'{arch} download is newer than the displayed version.')
        downloads[arch] = asset

    latest = [asset[0] for asset in downloads.values() if asset['version'] == version]
    require(latest and Counter(schema['downloadUrl']) == Counter(latest),
            'Structured data must list exactly the available downloads for the displayed version.')
    available_versions = {asset['version'] for asset in downloads.values()}

    expected = Counter({asset[0]: 1 for asset in downloads.values()})
    for name in READMES:
        readme = sources[name]
        # Validate both the headline and installation instructions independently.
        lines = [line for line in readme.splitlines() if DOWNLOAD_PREFIX in line]
        require(len(lines) == 2, f'{name}: expected a download headline and installation step.')
        require(re.search(r'LumaView ' + re.escape(version) + r'(?![\d.])', lines[0]),
                f'{name}: download headline version differs from the website.')
        for line in lines:
            urls = re.findall(re.escape(DOWNLOAD_PREFIX) + r'[^)\s]+', line)
            require(Counter(urls) == expected, f'{name}: download links differ from website buttons.')
            mentions = set(re.findall(r'(?<![\d.])' + VERSION + r'(?![\d.])', line))
            require(mentions <= available_versions, f'{name}: download text references an unavailable version.')
        for line in readme.splitlines():
            if 'Developer ID' in line and 'LumaView' in line:
                mentions = set(re.findall(r'(?<![\d.])' + VERSION + r'(?![\d.])', line))
                require(mentions <= available_versions, f'{name}: signing text references an unavailable version.')

    content = json.loads(sources[CONTENT])
    require(set(content) == LANGUAGES, 'Expected all seven website languages.')
    for lang, copy in content.items():
        versions = re.findall(r'v(' + VERSION + r')(?![\d.])', copy['downloadButton'])
        require(versions == [version], f'{lang}: download button version differs from structured data.')
        for key in RELEASE_COPY:
            mentions = set(re.findall(r'(?<![\d.])' + VERSION + r'(?![\d.])', copy[key]))
            require(mentions <= available_versions, f'{lang}: {key} references an unavailable version.')
    return version, downloads, content


def update_sources(sources, target):
    current, downloads, content = inspect_sources(sources)
    require(version_tuple(target) >= version_tuple(current), 'The public version cannot move backwards.')
    if target == current:
        return sources
    require(all(asset['version'] == current for asset in downloads.values()) and
            len({asset['signing'] for asset in downloads.values()}) == 1,
            'The current downloads have different versions or signing states. Update the release copy manually.')

    updated = dict(sources)
    # Only current release URLs, headings and signing text are versioned here.
    # References to older releases (including the preview installation guide) remain valid.
    for name in (*READMES, HTML):
        value = updated[name]
        for asset in downloads.values():
            value = value.replace(asset[0], asset[0].replace(current, target))
        if name == HTML:
            value = value.replace(f'"softwareVersion": "{current}"', f'"softwareVersion": "{target}"')
        else:
            value = '\n'.join(
                re.sub(r'(?<![\d.])' + re.escape(current) + r'(?![\d.])', target, line)
                if DOWNLOAD_PREFIX in line or 'Developer ID' in line else line
                for line in value.split('\n')
            )
        updated[name] = value

    for copy in content.values():
        for key in RELEASE_COPY:
            copy[key] = re.sub(r'(?<![\d.])' + re.escape(current) + r'(?![\d.])', target, copy[key])
    updated[CONTENT] = json.dumps(content, ensure_ascii=False, indent=2) + '\n'
    inspect_sources(updated)
    return updated


def regenerate(root, sources, updated):
    outputs = [*READMES, CONTENT, HTML, 'website/sitemap.xml', 'website/llms.txt', 'website/index.md']
    outputs.extend(f'website/{lang}/index.html' for lang in sorted(LANGUAGES))
    outputs.extend(f'website/{lang}/index.md' for lang in sorted(LANGUAGES - {'en'}))
    baseline = {name: (root / name).read_bytes() if (root / name).exists() else None for name in outputs}
    require(read_sources(root) == sources, 'Download sources changed before generation. Retry with the current files.')
    # Generate and validate in isolation before replacing any working-tree files.
    with tempfile.TemporaryDirectory(prefix='lumaview-downloads-') as directory:
        stage = Path(directory)
        shutil.copytree(root / 'website', stage / 'website')
        shutil.copyfile(root / 'search-content.config.json', stage / 'search-content.config.json')
        (stage / 'Scripts').mkdir()
        for script in ('build-website.py', 'search-content.py'):
            shutil.copyfile(root / 'Scripts' / script, stage / 'Scripts' / script)
        for name, value in updated.items():
            (stage / name).write_text(value, encoding='utf-8')
        for script in ('build-website.py', 'search-content.py'):
            subprocess.run([sys.executable, str(stage / 'Scripts' / script)], check=True)
            subprocess.run([sys.executable, str(stage / 'Scripts' / script), '--check'], check=True)
        inspect_sources(read_sources(stage))

        generated = {name: (stage / name).read_bytes() for name in outputs}
        for name in outputs:
            target = root / name
            require((target.read_bytes() if target.exists() else None) == baseline[name],
                    f'{name} changed during generation. Retry with the current files.')
        for name in outputs:
            target = root / name
            if baseline[name] != generated[name]:
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(generated[name])


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog=(
        'Supply X.Y.Z only after verifying both public DMGs and checksums. '
        'The existing signing mode is preserved. For a signing transition or staggered architecture release, '
        'edit the localized source copy and use --check. No network requests or publishing are performed.'
    ))
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument('--check', action='store_true', help='check README links, architecture, schema and locale versions without writing')
    group.add_argument('--version', metavar='X.Y.Z', help='update the current paired release and regenerate the website locally')
    args = parser.parse_args()
    try:
        sources = read_sources(ROOT)
        if args.check:
            version, _, _ = inspect_sources(sources)
            print(f'Public download references checked (v{version}).')
            return
        updated = update_sources(sources, args.version)
        regenerate(ROOT, sources, updated)
        print(f'Public download references regenerated (v{args.version}).')
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError) as error:
        parser.exit(1, f'Download references: {error}\n')


if __name__ == '__main__':
    main()
