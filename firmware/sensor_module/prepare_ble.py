#!/usr/bin/env python3
"""Stage the sensor sketch with the verified ArduinoBLE SPI patch."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

module = Path(__file__).resolve().parent
staging = Path(sys.argv[1]).resolve()
cli = [os.environ.get("ARDUINO_CLI", "arduino-cli")]
if os.environ.get("ARDUINO_CONFIG_FILE"):
    cli.extend(["--config-file", os.environ["ARDUINO_CONFIG_FILE"]])
data = Path(subprocess.check_output(cli + ["config", "get", "directories.data"], text=True).strip())
candidates = list(data.glob("internal/ArduinoBLE_2.1.0_*/ArduinoBLE"))
if len(candidates) != 1:
    sys.exit("Resolve the nano33iot-nina3 profile first to install ArduinoBLE 2.1.0.")
source, = candidates
patches = module / "patches"
expected = json.loads((patches / "ArduinoBLE-2.1.0-source-sha256.json").read_text())
for name, digest in expected.items():
    if hashlib.sha256((source / "src/utility" / name).read_bytes()).hexdigest() != digest:
        sys.exit(f"ArduinoBLE 2.1.0 source checksum mismatch for {name}")
target = staging / "ArduinoBLE"
shutil.copytree(source / "src", target / "src", dirs_exist_ok=True)
for name in ["library.properties", "LICENSE"]:
    if (source / name).exists():
        shutil.copyfile(source / name, target / name)
with (patches / "ArduinoBLE-2.1.0-command-response.patch").open("rb") as patch:
    subprocess.run(["patch", "--batch", "--forward", "-p1"], cwd=target, stdin=patch,
                   stdout=sys.stderr, check=True)
sketch = staging / "sensor_module"
sketch.mkdir(parents=True, exist_ok=True)
for file in [*module.glob("*.h"), *module.glob("*.ino")]:
    shutil.copyfile(file, sketch / file.name)
profile = (module / "sketch.yaml").read_text()
(sketch / "sketch.yaml").write_text(profile.replace("- ArduinoBLE (2.1.0)", "- dir: " + json.dumps(str(target))))
print(sketch)
