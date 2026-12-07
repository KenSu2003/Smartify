# Phone sound classifier (MediaPipe + YAMNet)

Offline ambient-sound detection for Smartify. The phone mic classifies events with
Google's MediaPipe Audio Classifier (YAMNet), then maps them to bracelet vibration
codes used by [the PlatformIO bracelet prototype](../bracelet-platformio/src/ble_patterns.cpp).

```
Phone mic → MediaPipe YAMNet → labels_map.json → BLE code 1 / 2 / 3 → bracelet
```

| Bracelet code | Pattern | Typical sounds |
| ---: | --- | --- |
| 1 | Slow (600 ms) | Knock, glass, shatter, baby cry |
| 2 | Medium (300 ms) | Doorbell, bell |
| 3 | Fast (150 ms) | Fire alarm, smoke alarm, siren |
| 0 | Stop | (manual / cooldown) |

This is the Sound Notifications equivalent we can ship ourselves. It does **not**
run on the Nano sensor boards.

## Layout

| Path | Purpose |
| --- | --- |
| `labels_map.json` | YAMNet display names → bracelet codes + score floor |
| `models/yamnet.tflite` | Downloaded model (gitignored; use the script below) |
| `python/classify_mic.py` | Live-mic scaffold; prints mapped codes |
| `android/SoundClassifierService.java` | Stub for a foreground `AudioRecord` service |
| `requirements.txt` | Python deps for the mic script |

## Python scaffold

From the repository root, with the project virtualenv active:

```sh
./venv/bin/pip install -r prototypes/phone-sound-classifier/requirements.txt
sh prototypes/phone-sound-classifier/download_model.sh
./venv/bin/python prototypes/phone-sound-classifier/python/classify_mic.py
```

Ctrl-C stops listening. The script prints top YAMNet labels and any bracelet code
that crosses the map threshold. BLE write is not wired yet.

## Android next step

To integrate the classifier with the [Android app](../../apps/android/README.md), add MediaPipe
`tasks-audio`, put `yamnet.tflite` in `assets/`, and run classification inside a
foreground service (see the Java stub). On a mapped hit, write the code byte to
the bracelet characteristic:

- Service UUID `19b20000-e8f2-537e-4f6c-d104768a1214`
- Code UUID `19b20001-e8f2-537e-4f6c-d104768a1214`
