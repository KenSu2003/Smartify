# Doorbell node: button and LED bench prototype

Arduino Nano 33 IoT, powered by USB. This version detects the doorbell button,
debounces both buttons, and demonstrates the LEDs. BLE, pairing, bracelet
delivery and real-doorbell isolation are not implemented. The buzzer is disabled.

## Connections

Unplug USB before moving wires. Use the Nano's **3V3**, not 5V, for the pull-ups.
Connect Nano GND and all circuit grounds to the same breadboard ground rail.

| Signal | Wiring |
| --- | --- |
| Doorbell button S1 | D2 → 1 kΩ → S1 input node; node → 10 kΩ → 3V3; node → button → GND |
| Second button S2 | D4 → 1 kΩ → S2 input node; node → 10 kΩ → 3V3; node → button → GND |
| Green LED | D6 → 2.2 kΩ → LED anode (+); cathode (−) → GND |
| Red LED | D7 → 2.2 kΩ → LED anode (+); cathode (−) → GND |
| D5 | Reserved for an external buzzer driver; leave disconnected for this test |
| D8 | Optional 10 ms event test pulse; leave disconnected for this test |

Both buttons are active LOW and use external 10 kΩ pull-ups. A press and release
must each remain stable for 30 ms. A button held during power-up must be released
before it can generate an event. Keep exposed leads from touching adjacent parts.

### Working LED placement, checked 7 October 2026

On a standard breadboard, a–e share each numbered row; f–j share that row on the
other side of the center gap. The power rails are separate from these rows.

| Connection | Green | Red |
| --- | --- | --- |
| Arduino wire | D6 → a16 | D7 → f16 |
| 2.2 kΩ resistor | b16–b17 | g16–g17 |
| LED anode (+), long leg | a17 | f17 |
| LED cathode (−), flat side / short leg | a18 | f18 |
| Ground jumper | b18 → GND rail | g18 → the same GND rail |

This replaces the earlier LED wiring in rows 12–15. All LED ground jumpers use
the rail actually connected to Nano GND, even for the LED across the center gap.

## Upload

1. Install Arduino SAMD Boards; select **Arduino Nano 33 IoT** and this board's port.
2. Open `Smartify_Doorbell_Bench/Smartify_Doorbell_Bench.ino`. Keep `ButtonLogic.h`
   in the same folder. No additional Arduino libraries are required.
3. Upload and open Serial Monitor at **115200 baud**.

CLI equivalent, from this `doorbell-node` directory:

```sh
arduino-cli compile --fqbn arduino:samd:nano_33_iot Smartify_Doorbell_Bench
arduino-cli board list
# Replace YOUR_PORT with the doorbell board's port, then close Serial Monitor.
arduino-cli upload --fqbn arduino:samd:nano_33_iot --port YOUR_PORT Smartify_Doorbell_Bench
```

## Expected behavior

- S1: one `DOORBELL event=N` line and one 150 ms green flash per press. Holding
  the button does not repeat the event; green goes off while the button is held.
- S2: one `SETUP button test (pairing is not implemented)` line per press.
  Red stays on while held and turns off after release. This is only a button test.
- Release both buttons: both LEDs off. The firmware starts without a Serial
  Monitor connection and does not wait for it.

## Verification status — 7 October 2026

- Nano 33 IoT compilation passed with Arduino SAMD core 1.8.14: 12,200 bytes
  flash, 3,588 bytes RAM. USB upload completed with successful flash verification.
- Builder confirmed the green LED flashes once and turns off during a five-second
  hold; the event does not repeat. Eight separate S2 presses produced eight messages.
- Builder confirmed red turns on while S2 is held and off on release after moving
  the LEDs to the placement above. These are user-observed bench checks, not a
  complete electrical inspection or end-to-end system test.
- Host tests cover debounce, held presses, release/rearm, startup-held input,
  short pulses, timer rollover and actual-sketch output timing.
- Buzzer operation, BLE, physical bracelet vibration, the ≤500 ms p95 latency
  target, real-doorbell input and isolated fixture tests remain unverified.

Run host tests from this directory with a C++11 compiler:

```sh
c++ -std=c++11 -Wall -Wextra -Werror tests/button_logic_test.cpp -o /tmp/doorbell_button_test
/tmp/doorbell_button_test
c++ -std=c++11 -Wall -Wextra -Werror tests/sketch_test.cpp -o /tmp/doorbell_sketch_test
/tmp/doorbell_sketch_test
```

## Team integration notes

Reviewed the team's `bracelet`, `fire-alarm`, `acoustic_node` and `acoustic_demo`
branches on 7 October 2026. Raul's current bracelet firmware runs DRV2605L effects
locally; Ken's acoustic firmware classifies sound locally. Neither implements a
BLE interface for this doorbell to use yet. Agree the BLE roles, UUIDs, event
format, acknowledgement/retry and duplicate handling before integration.

Ken's acoustic detector targets the SFM-27 tone around 3.5 kHz. A doorbell using
an SFM-27 could therefore trigger its fire-alarm classification. That is a risk
inferred from the code, not a tested interaction. Keep `ENABLE_BUZZER` at `0`
until the driver/load are qualified and the team tests sound discrimination.
The available IRLD014 also has no guaranteed maximum on-resistance at a 3.3 V
gate drive; its load-switching performance has not been validated in this build.

`upload_acoustic_demo.sh` assigns every detected Nano 33 IoT to the acoustic role.
Do not run it with the doorbell connected unless its selection logic is changed:
it could overwrite this sketch. Use the explicit doorbell upload above instead.

Teammates' source files and branches are not part of this module's changes.
