#!/usr/bin/env python3
"""Compile the real ArduinoBLE sources against its upstream host Arduino stubs."""
import os
from pathlib import Path
import subprocess
import shutil
import sys
import tempfile
root=Path(__file__).resolve().parent
source=Path(sys.argv[1]).resolve()
stubs=Path(sys.argv[2]).resolve()/'extras/test'
crypto=next(Path(sys.argv[2]).resolve().parents[1].glob('Crypto_0.4.0_*/Crypto/src'))
sources=[crypto/name for name in ['AES128.cpp','AESCommon.cpp','BlockCipher.cpp','Crypto.cpp']]
for folder in ['', 'local','remote','utility']:
    for p in (source/'src'/folder).glob('*.cpp'):
        if not p.name.startswith('HCI') or p.name=='HCI.cpp':sources.append(p)
sources += [stubs/'src/Arduino.cpp',stubs/'src/util/Common.cpp',stubs/'src/util/String.cpp',stubs/'src/util/itoa.c',root/'tests/arduino_ble_response.cpp']
with tempfile.TemporaryDirectory(prefix='smartify-ble-test-') as temp:
    exe=str(Path(temp)/'ble-test')
    shutil.copyfile(stubs/'include/util/itoa.h',Path(temp)/'itoa.h')
    cmd=['clang++','-std=c++14','-include','cstring','-include','cstdio','-w','-o',exe]
    for p in [crypto,Path(temp),stubs/'include',stubs/'include/util',source/'src',source/'src/utility']:
        cmd += ['-iquote' if p==stubs/'include/util' else '-I',str(p)]
    subprocess.run(cmd+list(map(str,sources)),check=True)
    results=[subprocess.run([exe],env={**os.environ,'SMARTIFY_BLE_TEST_CASE':case}).returncode for case in ['response','connection','reconnect']]
    sys.exit(0 if all(code==0 for code in results) else 1)
