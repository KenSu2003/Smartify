# iPhone architecture

The app connects to a screenless Smartify bracelet, reads DeviceInfo and sends one finite vibration request. The English UI uses smoked black, platinum silver and moon white.

## Components

- `SmartifyCore`: validates 20-byte packets and tracks each preview request.
- `CoreBluetoothTransport`: scans, connects, subscribes to Result and reads DeviceInfo on the main queue.
- `BraceletStore`: exposes connection state and enables one pending request at a time.
- SwiftUI views: Home, Devices, Settings and the future alarm entry.
- `Resources/Explorer`: local 3D model, wiring and prototype-photo comparison. Native screens handle BLE commands.
- `MockBraceletTransport`: Debug simulation selected in Settings and marked by a simulation banner.

The app targets iOS 17+ and uses SwiftUI, Core Bluetooth, Foundation and WebKit. It scans service `19B20000-E8F2-537E-4F6C-D104768A1214`. A validated DeviceInfo and active Result subscription enable **Test vibration**.

The transaction matches operation and request ID. It expires after three seconds and clears on disconnect or app backgrounding. A new manual tap starts a new request. Firmware BUSY, invalid packets, missing characteristics and Bluetooth permission errors produce recovery messages.

Alarm configuration and live household sensor status are planned integrations. See the [BLE contract](Bracelet-BLE-Interface.md), [current validation](../../../docs/Validation.md) and [hardware handoff](../../../docs/Hardware-Handoff.md).
