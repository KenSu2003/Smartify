#!/bin/sh
set -eu
task_root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
task_apk="$task_root/apps/android/app/build/outputs/apk/debug/app-debug.apk"
test -f "$task_apk"
mkdir -p "$task_root/apps/android/downloads"
cp "$task_apk" "$task_root/apps/android/downloads/Smartify-Android.apk"
python3 - "$task_root" <<'PY'
import hashlib, json, pathlib, subprocess, sys
root = pathlib.Path(sys.argv[1])
out = root / 'apps/android/downloads'
apk = out / 'Smartify-Android.apk'
sha = hashlib.sha256(apk.read_bytes()).hexdigest()
(out / 'SHA256SUMS').write_text(f'{sha}  Smartify-Android.apk\n', encoding='utf-8')
revision = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
(out / 'build.json').write_text(json.dumps({'version':'0.1.0','sourceCommit':revision,'sha256':sha,'variant':'debug','minimumAndroid':'8.0','targetAPI':36}, indent=2)+'\n', encoding='utf-8')
print(f'Packaged {apk.name} ({apk.stat().st_size:,} bytes) from {revision[:12]}')
PY
