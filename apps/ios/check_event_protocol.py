#!/usr/bin/env python3
"""Compare real firmware snapshots with the fixtures consumed by Swift tests."""
from pathlib import Path
import os
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
fixture = root / 'apps/ios/Smartify/Tests/SmartifyCoreTests/Fixtures/event-sync-v1.json'
with tempfile.TemporaryDirectory(prefix='smartify-event-wire-') as temp:
    executable = Path(temp) / 'event-vectors'
    subprocess.run([os.environ.get('CXX', 'c++'), '-std=c++11', '-Wall', '-Wextra', '-Werror',
                    str(root / 'firmware/bracelet/tests/event_vectors.cpp'), '-o', str(executable)], check=True)
    if subprocess.check_output([str(executable)]) != fixture.read_bytes():
        raise SystemExit('FAIL: firmware events differ from the Swift fixture.')
    print('PASS: firmware event snapshot matches the Swift fixture', flush=True)
    subprocess.run(['swift', 'test', '--package-path', str(root / 'apps/ios/Smartify'),
                    '--scratch-path', '/tmp/smartify-event-sync-swift'], check=True)
