#!/usr/bin/env python3
# SPDX-License-Identifier: MPL-2.0
"""Build/run independent native pane checks; visible input uses TURF_TEST_SCREEN."""
import argparse
import json
import os
from pathlib import Path
import platform
import plistlib
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sanitizers', action='store_true', help='Also run ASan/UBSan builds')
    parser.add_argument('--mode', choices=('all', 'input', 'crash', 'alloc'), default='all')
    parser.add_argument('--output-dir', type=Path)
    args = parser.parse_args()
    if platform.system() != 'Darwin':
        parser.error('Requires macOS and a native desktop session')
    if args.mode in ('all', 'input') and not os.environ.get('TURF_TEST_SCREEN'):
        parser.error('Set TURF_TEST_SCREEN to select the display for visible input tests')
    output = args.output_dir or Path(tempfile.mkdtemp(prefix='turf-pane-checks-', dir='/tmp'))
    output.mkdir(parents=True, exist_ok=True)
    print(f'Pane test artifacts: {output}', flush=True)
    report = {'platform': platform.platform(), 'results': []}
    plist = Path('/System/Library/Frameworks/WebKit.framework/Resources/Info.plist')
    if plist.exists():
        report['webkit'] = plistlib.loads(plist.read_bytes()).get('CFBundleVersion')
    compiler = shutil.which('clang')
    if not compiler:
        parser.error('Apple Clang is required')
    report['compiler'] = subprocess.check_output([compiler, '--version'], text=True).splitlines()[0]
    env = os.environ.copy()
    env['TMPDIR'] = '/tmp'

    def run(name, command):
        result = subprocess.run(command, cwd=ROOT, env=env, capture_output=True, text=True, timeout=180)
        (output / f'{name}.log').write_text(result.stdout + result.stderr)
        report['results'].append({'name': name, 'command': command, 'exit': result.returncode})
        (output / 'report.json').write_text(json.dumps(report, indent=2))
        print(result.stdout + result.stderr, end='', flush=True)
        if result.returncode:
            raise SystemExit(f'FAIL {name}; see {output}')

    for sanitized in ([False, True] if args.sanitizers else [False]):
        variant = 'sanitized' if sanitized else 'native'
        binary = output / f'pane-{variant}'
        flags = ['-g', '-fobjc-arc', '-Wall', '-Wextra', '-Werror']
        if sanitized:
            flags += ['-fsanitize=address,undefined', '-fno-omit-frame-pointer']
        run(f'build-{variant}', [compiler, *flags, 'tests/pane_verification_macos.m',
                                'src/platforms/macos/pane.m', '-framework', 'Cocoa',
                                '-framework', 'WebKit', '-o', str(binary)])
        env['ASAN_OPTIONS'] = 'halt_on_error=1'
        env['UBSAN_OPTIONS'] = 'halt_on_error=1:print_stacktrace=1'
        for mode in (('input', 'crash', 'alloc') if args.mode == 'all' else (args.mode,)):
            run(f'{variant}-{mode}', [str(binary), mode])
    print('PASS: all requested macOS pane checks', flush=True)


if __name__ == '__main__':
    main()
