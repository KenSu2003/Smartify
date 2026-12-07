# Radio formats

Two device families advertise names of the form `SMARTIFY-XXXXXXXX-NNN`. The meaning of `NNN` depends on the sender.

| Suffix | Sensor module · vibration pattern | Household transmitter · event |
| --- | --- | --- |
| `000` | Idle | Idle |
| `001` | Slow | Fire |
| `002` | Medium | Doorbell |
| `003` | Fast | Sound |

The [sensor module](../firmware/sensor_module/README.md) publishes the selected pattern on a connectable Bluetooth service. Its name alone cannot tell a receiver which sensor triggered the pattern.

The [doorbell](../firmware/doorbell) and [numbered acoustic prototype](../prototypes/SmartifyAcoustic) send a 24-byte manufacturer packet. It carries a source ID, boot session and sequence number. The [bracelet](../firmware/bracelet/README.md) uses those fields to recognize repeats. See the [household packet layout](Household-Alerts.md) for offsets and the legacy name fallback.

The native apps use a separate [phone-to-bracelet service](../apps/ios/Smartify/Docs/Bracelet-BLE-Interface.md) for commands, results and event history.
