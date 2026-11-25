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
import threading

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sanitizers', action='store_true', help='Also run ASan/UBSan builds')
    parser.add_argument('--mode', choices=('all', 'input', 'crash', 'alloc', 'capture', 'transform'), default='all')
    parser.add_argument('--interactive', action='store_true',
                        help='Keep the transform fixture open for physical input checks')
    parser.add_argument('--output-dir', type=Path)
    args = parser.parse_args()
    if args.interactive and args.mode != 'transform':
        parser.error('--interactive requires --mode transform')
    if args.interactive and args.sanitizers:
        parser.error('Run --sanitizers separately without --interactive for automated checks')
    if platform.system() != 'Darwin':
        parser.error('Requires macOS and a native desktop session')
    if args.mode in ('all', 'input', 'transform') and not os.environ.get('TURF_TEST_SCREEN'):
        parser.error('Set TURF_TEST_SCREEN to select the display for visible tests')
    output = args.output_dir or Path(tempfile.mkdtemp(prefix='turf-pane-checks-', dir='/tmp'))
    output = output.resolve()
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

    def run(name, command, interactive=False):
        log = output / f'{name}.log'
        if interactive:
            # Tee readiness/instructions immediately while retaining the usual log.
            with log.open('w') as transcript, subprocess.Popen(
                command, cwd=ROOT, env=env, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, text=True,
            ) as process:
                def relay():
                    for line in process.stdout:
                        transcript.write(line)
                        transcript.flush()
                        print(line, end='', flush=True)

                reader = threading.Thread(target=relay)
                reader.start()
                try:
                    exit_code = process.wait(timeout=1860)
                finally:
                    if process.poll() is None:
                        process.terminate()
                        try:
                            process.wait(timeout=5)
                        except subprocess.TimeoutExpired:
                            process.kill()
                            process.wait()
                    reader.join()
        else:
            result = subprocess.run(command, cwd=ROOT, env=env, capture_output=True, text=True, timeout=180)
            log.write_text(result.stdout + result.stderr)
            print(result.stdout + result.stderr, end='', flush=True)
            exit_code = result.returncode
        report['results'].append({'name': name, 'command': command, 'exit': exit_code})
        (output / 'report.json').write_text(json.dumps(report, indent=2))
        if exit_code:
            raise SystemExit(f'FAIL {name}; see {output}')

    for sanitized in ([False, True] if args.sanitizers else [False]):
        variant = 'sanitized' if sanitized else 'native'
        binary = output / f'pane-{variant}'
        flags = ['-g', '-fobjc-arc', '-Wall', '-Wextra', '-Werror']
        if sanitized:
            flags += ['-fsanitize=address,undefined', '-fno-omit-frame-pointer']
        if args.mode not in ('capture', 'transform'):
            run(f'build-{variant}', [compiler, *flags, 'tests/pane_verification_macos.m',
                                    'src/platforms/macos/pane.m', '-framework', 'Cocoa',
                                    '-framework', 'WebKit', '-o', str(binary)])
        env['ASAN_OPTIONS'] = 'halt_on_error=1'
        env['UBSAN_OPTIONS'] = 'halt_on_error=1:print_stacktrace=1'
        for mode in (('input', 'crash', 'alloc', 'capture') if args.mode == 'all' else (args.mode,)):
            if mode == 'transform':
                transform_binary = output / f'pane-transform-{variant}'
                run(f'build-transform-{variant}', [compiler, *flags, 'tests/pane_transform_macos.m',
                    'src/platforms/macos/pane.m', '-framework', 'Cocoa', '-framework', 'WebKit', '-o', str(transform_binary)])
                artifacts = output / f'transform-{variant}'
                command = [str(transform_binary), str(artifacts)]
                if args.interactive:
                    command.append('--interactive')
                run(f'{variant}-transform', command, interactive=args.interactive)
            elif mode == 'capture':
                capture_binary = output / f'pane-capture-{variant}'
                run(f'build-capture-{variant}', [compiler, *flags, 'tests/pane_capture_macos.m',
                    'src/platforms/macos/pane.m', '-framework', 'Cocoa', '-framework', 'WebKit', '-o', str(capture_binary)])
                run(f'{variant}-capture', [str(capture_binary)])
            else:
                run(f'{variant}-{mode}', [str(binary), mode])
    if args.interactive:
        print('Interactive session completed; review interactive.json and human observations.', flush=True)
    else:
        print('PASS: all requested macOS pane checks', flush=True)


if __name__ == '__main__':
    main()
