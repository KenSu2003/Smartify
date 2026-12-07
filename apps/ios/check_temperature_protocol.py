#!/usr/bin/env python3
import json
import pathlib
import subprocess
import tempfile
root = pathlib.Path(__file__).resolve().parents[2]
expected = json.loads((root / 'apps/ios/Smartify/Tests/SmartifyCoreTests/Fixtures/temperature-v1.json').read_text())
with tempfile.TemporaryDirectory(prefix='smartify-temperature-vectors-') as directory:
    binary = str(pathlib.Path(directory) / 'vectors')
    subprocess.run(['c++', '-std=c++11', str(root / 'firmware/sensor_module/tests/temperature_vectors.cpp'), '-o', binary], check=True)
    actual = dict(line.split() for line in subprocess.check_output([binary], text=True).splitlines())
    assert actual == expected, (actual, expected)
print('C++ packets match the shared Swift temperature-v1 fixture including final-demo thresholds.')
