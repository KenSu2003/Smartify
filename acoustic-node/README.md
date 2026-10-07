# Acoustic node (steps 1–3)

Arduino Nano 33 IoT + **MAX4466** microphone amp.

1. Reads mic amplitude from the MAX4466  
2. Prints **`loud sound`** when amplitude is above a threshold  
3. If loud **and** strong energy near **~3 kHz**, prints **`fire alarm`**  

`~3 kHz` matches SFM-27 datasheet resonant frequency (**3000 ± 500 Hz**).  
BLE comes later.

## Wiring

Nano 33 IoT is **3.3 V**. Power the MAX4466 from **3.3 V**.

| MAX4466 | Nano 33 IoT |
|---------|-------------|
| VCC | **3.3 V** |
| GND | GND |
| OUT | **A0** |

## Upload

1. Arduino IDE → **Arduino SAMD Boards (32-bits ARM Cortex-M0+)**  
2. **Tools → Board → Arduino Nano 33 IoT**  
3. Select the port  
4. Open `acoustic_node/acoustic_node.ino` → Upload  
5. **Serial Monitor @ 115200** (not the Output panel)

## Tuning

Watch Serial lines like:

```text
amplitude: 820 | tone_score: 12.4 | freq_zcr: 3050 Hz | freq_peak: 3000 Hz | loud sound | fire alarm
```

| Field | Meaning |
|-------|---------|
| `tone_score` | Strength of ~3 kHz vs overall loudness (not Hz) |
| `freq_zcr` | Estimated frequency from zero-crossings (Hz) |
| `freq_peak` | Strongest bin in 2.2–3.8 kHz via Goertzel (Hz) |

| Constant | Meaning |
|----------|---------|
| `LOUD_THRESHOLD` | Peak-to-peak amplitude for “loud” |
| `TARGET_FREQ_HZ` | Tone center for score (default 3000) |
| `FIRE_TONE_SCORE_MIN` | How “3 kHz-ish” it must be (default 8.0) |

- Clap / talk → often `loud sound`, low `tone_score`, messy freqs  
- SFM-27 near mic → `freq_*` near **2500–3500**, higher `tone_score` → `fire alarm`  

Estimates are approximate (mic + ADC limits). Raise `FIRE_TONE_SCORE_MIN` if claps false-trigger.
