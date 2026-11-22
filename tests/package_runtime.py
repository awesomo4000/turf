#!/usr/bin/env python3
# SPDX-License-Identifier: MPL-2.0
"""Exercise the independent package consumer on Linux/Xvfb or a Windows desktop."""
import argparse
import base64
import os
from pathlib import Path
import subprocess
import tempfile
import uuid
from automation_macos import client
from automation_diagnostics_macos import wait


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('binary', type=Path)
    args = parser.parse_args()
    if os.name == 'nt':
        from automation_windows_protocol import test_directory
        directory = test_directory()
    else:
        directory = tempfile.TemporaryDirectory(prefix='turf-package-runtime-', dir='/tmp')
    with directory as name:
        folder = Path(name)
        endpoint = r'\\.\pipe\turf-package-' + uuid.uuid4().hex if os.name == 'nt' else str(folder / 'control.sock')
        env = os.environ.copy()
        env['WEBVIEW2_USER_DATA_FOLDER'] = str(folder / 'profile')
        with (folder / 'host.log').open('w+') as log:
            process = subprocess.Popen([str(args.binary.resolve()), endpoint], env=env, stdout=log, stderr=log)
            try:
                def ready():
                    assert process.poll() is None, 'Consumer exited during startup'
                    try:
                        return client.request(endpoint, 'info')
                    except (OSError, RuntimeError):
                        return False
                info = wait(ready, timeout=30)
                assert info['capabilities']['screenshotRegion'] is True
                def evaluate(expression):
                    return client.request(endpoint, 'evaluate', {'expression': expression})['value']
                wait(lambda: evaluate('document.title') == 'Package consumer')
                shown = client.request(endpoint, 'show')
                assert shown['visible'] and not shown['focused'], shown
                # Wait for a frame after showing before native pixel capture.
                evaluate('new Promise(r => requestAnimationFrame(() => requestAnimationFrame(() => r(true))))')
                shot = client.request(endpoint, 'screenshot', {'rect': {'x': 0, 'y': 0, 'width': 40, 'height': 30}})
                assert shot['width'] > 0 and shot['height'] > 0, shot
                assert base64.b64decode(shot['data']).startswith(b'\x89PNG\r\n\x1a\n')
                assert shot['region']['width'] == 40 and shot['region']['height'] == 30
                client.request(endpoint, 'navigate', {'url': 'about:blank'})
                assert evaluate('location.href') == 'about:blank'
                client.request(endpoint, 'close')
                assert process.wait(timeout=15) == 0
                if os.name != 'nt':
                    assert not Path(endpoint).exists(), 'Socket left behind'
                print('PASS: package consumer startup, evaluation, unfocused show, regional PNG, navigation, shutdown')
            except BaseException:
                log.seek(0)
                print(log.read())
                raise
            finally:
                if process.poll() is None:
                    process.terminate()
                    process.wait(timeout=15)


if __name__ == '__main__':
    main()
