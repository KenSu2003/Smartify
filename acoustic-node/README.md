# Acoustic node (steps 1 & 2)

Arduino Nano 33 IoT + **MAX4466** microphone amp.

Right now this sketch only:

1. Reads mic amplitude from the MAX4466  
2. Prints **`loud sound`** when amplitude is above a threshold  

BLE and fire-alarm tone filtering come later.

## Wiring

Nano 33 IoT is **3.3 V**. Power the MAX4466 from **3.3 V**.

| MAX4466 | Nano 33 IoT |
|---------|-------------|
| VCC | **3.3 V** |
| GND | GND |
| OUT | **A0** |

## Upload

1. Arduino IDE → board package **Arduino SAMD Boards (32-bits ARM Cortex-M0+)**  
2. **Tools → Board → Arduino Nano 33 IoT**  
3. Select the port  
4. Open `acoustic_node/acoustic_node.ino` → Upload  
5. **Serial Monitor @ 115200** (use **Serial Monitor**, not the Output panel)

On this board, Serial is native USB — open the monitor, then tap reset if needed.

## Tuning

In the sketch, change:

- `LOUD_THRESHOLD` — raise if it triggers too easily; lower if it never triggers  
- Watch `amplitude: ...` lines while you clap / play a tone near the mic  

Typical quiet room: low hundreds or less. Loud events: clearly higher. Pick a threshold in between.
