#!/usr/bin/env python3
"""Build an independent Zig consumer using only Turf package manifest files."""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--zig', default='zig')
    parser.add_argument('--target', help='Optional Zig cross-compilation target')
    args = parser.parse_args()
    compiler = shutil.which(args.zig)
    if not compiler:
        parser.error(f'Zig compiler not found: {args.zig}')
    with tempfile.TemporaryDirectory(prefix='turf-package-export-') as temp:
        folder = Path(temp)
        package = folder / 'turf'
        package.mkdir()
        # The package manifest uses a literal string list for .paths.
        manifest = (ROOT / 'build.zig.zon').read_text()
        paths = re.search(r'\.paths\s*=\s*\.\{(.*?)\}', manifest, re.S)
        assert paths, 'Missing package .paths list'
        for name in re.findall(r'"([^"]+)"', paths.group(1)):
            source = ROOT / name
            if source.is_dir():
                shutil.copytree(source, package / name)
            else:
                shutil.copy2(source, package / name)
        consumer = folder / 'consumer'
        shutil.copytree(ROOT / 'tests/fixtures/package', consumer,
                        ignore=shutil.ignore_patterns('.zig-cache', 'zig-out'))
        manifest = consumer / 'build.zig.zon'
        manifest.write_text(manifest.read_text().replace('"../../.."', '"../turf"'))
        command = [compiler, 'build']
        if args.target:
            command.append(f'-Dtarget={args.target}')
        subprocess.run(command, cwd=consumer, check=True)
        if args.target and 'windows' in args.target:
            loader = consumer / 'zig-out/bin/WebView2Loader.dll'
            assert loader.is_file() and loader.stat().st_size > 0
        if not args.target:
            suffix = '.exe' if os.name == 'nt' else ''
            subprocess.run([str(consumer / f'zig-out/bin/turf-package-consumer{suffix}')], check=True)
        print('PASS: independent consumer builds using only package manifest files')


if __name__ == '__main__':
    main()
