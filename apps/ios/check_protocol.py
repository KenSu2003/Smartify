#!/usr/bin/env python3
"""Run the C++ firmware, compare its saved vectors, and test the real Swift consumer."""
from pathlib import Path
import os
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
fixture = root / 'apps/ios/Smartify/Tests/SmartifyCoreTests/Fixtures/phone-link-v2.json'
with tempfile.TemporaryDirectory(prefix='smartify-wire-') as temp:
    executable = Path(temp) / 'wire-vectors'
    subprocess.run([os.environ.get('CXX', 'c++'), '-std=c++11', '-Wall', '-Wextra', '-Werror',
                    str(root / 'firmware/bracelet/tests/wire_vectors.cpp'), '-o', str(executable)], check=True)
    actual = subprocess.check_output([str(executable)])
    if actual != fixture.read_bytes():
        raise SystemExit('FAIL: firmware wire output differs from the Swift fixture. Review both implementations before updating it.')
    print('PASS: real firmware output matches the shared Swift fixture', flush=True)
    subprocess.run(['swift', 'test', '--package-path', str(root / 'apps/ios/Smartify'),
                    '--scratch-path', str(Path(temp) / 'swift')], check=True)
