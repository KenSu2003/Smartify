# Acoustic node (steps 1–3)

Arduino Nano 33 IoT + **MAX4466** microphone amp.

1. Reads mic amplitude from the MAX4466  
2. Prints **`loud sound`** when amplitude is above a threshold  
3. If peak is near **~3.5 kHz** and `score_3500` is strong, prints **`fire alarm`**  

Target matches SFM-27 bench readings (**freq_peak ≈ 3500 Hz**, scores often 200–300).  
Datasheet resonant frequency is **3000 ± 500 Hz**. BLE comes later.

## Loud vs fire

Filtering is in good shape for the demo: fire requires in-band peak + `score_3500`, or a hard override when **`score_3500 > 300`**. That largely separates claps/voice (`loud sound`) from the SFM-27 tone. Edge cases at odd distances/gain may still need tuning; BLE / fused heat+acoustic can harden further later.

## Wiring

Nano 33 IoT is **3.3 V**. Power the MAX4466 from **3.3 V**.

| MAX4466 | Nano 33 IoT |
|---------|-------------|
| VCC | **3.3 V** |
| GND | GND |
| OUT | **A0** |

## Upload

From repo root (preferred):

```bash
./upload_acoustic_demo.sh --acoustic
```

Or Arduino IDE:

1. **Arduino SAMD Boards (32-bits ARM Cortex-M0+)**  
2. **Tools → Board → Arduino Nano 33 IoT**  
3. Select the port  
4. Open `acoustic_node/acoustic_node.ino` → Upload  
5. **Serial Monitor @ 115200** (not the Output panel)

## Tuning

Watch Serial lines like:

```text
amp: 120 | fs: 21000 | freq_zcr: 3400 Hz | freq_peak: 3500 Hz | tone_score: 80.0 | score_3500: 220.0 | fire alarm
```

| Field | Meaning |
|-------|---------|
| `score_3500` | Energy at 3500 Hz vs RMS (main fire cue) |
| `tone_score` | Energy at `freq_peak` vs RMS (debug only; not used alone for fire) |
| `freq_zcr` | Estimated frequency from zero-crossings (Hz) |
| `freq_peak` | Strongest Goertzel bin in the search range (Hz) |

| Constant | Meaning |
|----------|---------|
| `LOUD_THRESHOLD` | Peak-to-peak amplitude for “loud sound” |
| `FIRE_TARGET_HZ` | Tone center for `score_3500` (default 3500) |
| `FIRE_FREQ_MIN/MAX_HZ` | Allowed `freq_peak` band for fire |
| `FIRE_TONE_SCORE_MIN` | Minimum `score_3500` for fire (with peak + amp gates) |
| `FIRE_SCORE_HARD_MIN` | If `score_3500` is **above 300**, fire alarm regardless of peak/amp |
| `FIRE_AMP_MIN` | Minimum amp so quiet noise cannot fire |

- Clap / talk → often `loud sound`, low `score_3500`, peak outside band  
- SFM-27 near mic → `freq_peak` ~2800–4200, high `score_3500` → `fire alarm`  

Estimates are approximate (mic + ADC limits). Raise `FIRE_TONE_SCORE_MIN` or widen the streak if voice/claps false-trigger.
