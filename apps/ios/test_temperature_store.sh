#!/bin/sh
set -eu
task_root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
task_temp=$(mktemp -d /tmp/smartify-temperature-store.XXXXXX)
trap 'rm -rf "$task_temp"' EXIT
python3 - "$task_root" "$task_temp" <<'PY'
import pathlib,sys,json
root=pathlib.Path(sys.argv[1]);target=pathlib.Path(sys.argv[2]);sources=target/'Sources/StoreChecks';sources.mkdir(parents=True)
for source in [root/'apps/ios/Smartify/App/TemperatureTransport.swift',root/'apps/ios/Smartify/App/TemperatureStore.swift',root/'apps/ios/temperature_store.swift']:
    (sources/source.name).symlink_to(source)
(target/'Package.swift').write_text('// swift-tools-version: 5.9\nimport PackageDescription\nlet package=Package(name:"StoreChecks",platforms:[.macOS(.v14)],dependencies:[.package(path:'+json.dumps(str(root/'apps/ios/Smartify'))+')],targets:[.executableTarget(name:"StoreChecks",dependencies:[.product(name:"SmartifyCore",package:"Smartify")])])\n')
PY
swift run --package-path "$task_temp" StoreChecks
