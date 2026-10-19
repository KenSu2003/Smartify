import SwiftUI

struct DevicesView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        if bracelet.working { ProgressView().tint(SmartifyStyle.moon) }
                        else { Image(systemName: bracelet.isReady ? "checkmark.circle" : "link") }
                        Text(bracelet.statusTitle).font(.headline).accessibilityIdentifier("connection-status")
                    }
                    if !bracelet.message.isEmpty {
                        Text(bracelet.message).font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !bracelet.isReady {
                        Button(bracelet.working ? "Cancel" : "Scan for bracelet") {
                            if bracelet.working { bracelet.disconnect() } else { bracelet.scan() }
                        }.buttonStyle(PrimaryAction()).accessibilityIdentifier("scan-button")
                    }
                }.padding(.vertical, 8)
            }.listRowBackground(SmartifyStyle.surface)

            if !bracelet.candidates.isEmpty {
                Section("Nearby") {
                    ForEach(bracelet.candidates) { candidate in
                        Button { bracelet.connect(candidate) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(candidate.name).foregroundStyle(SmartifyStyle.text)
                                    Text("ID ending \(candidate.id.uuidString.suffix(4))").font(.caption).foregroundStyle(SmartifyStyle.silver)
                                }
                                Spacer(); Image(systemName: "chevron.right").font(.footnote)
                            }.frame(minHeight: 44)
                        }.disabled(bracelet.phase == .connecting).accessibilityIdentifier("connect-candidate")
                    }.listRowBackground(SmartifyStyle.surface)
                }
            }
            if let device = bracelet.device, bracelet.isReady {
                Section {
                    LabeledContent("Name", value: bracelet.deviceName)
                    LabeledContent("Device ID", value: device.sourceLabel).accessibilityIdentifier("device-id")
                    LabeledContent("Mode", value: device.mode.label)
                    LabeledContent("Protocol", value: "1")
                    LabeledContent("Pattern version", value: String(device.patternVersion))
                    Button(bracelet.syncing ? "Syncing…" : (bracelet.syncAvailable ? "Sync now" : "Refresh")) { bracelet.refresh() }
                        .disabled(bracelet.pending || bracelet.syncing).accessibilityIdentifier("sync-button")
                } header: { Text("Bracelet") } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if bracelet.syncing {
                            Text("Syncing events…")
                        } else if let failure = bracelet.syncFailure {
                            Text(failure)
                        } else if bracelet.syncedThisConnection, let saved = bracelet.savedHistory {
                            LastSyncView(date: saved.syncedAt).accessibilityIdentifier("device-last-sync")
                        } else {
                            Text(bracelet.syncMessage)
                        }
                        if !device.concurrentAlerts {
                            Text("Household alerts are unavailable while connected.")
                                .accessibilityIdentifier("alerts-availability")
                        }
                    }
                }.listRowBackground(SmartifyStyle.surface)
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Try one vibration").font(.headline)
                        Text(device.canPreview ? bracelet.previewMessage : "To test vibration, use compatible firmware and turn on Setup mode.")
                            .font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("preview-status")
                        Button { bracelet.preview() } label: {
                            Label(bracelet.pending ? "Sending…" : "Test vibration", systemImage: "waveform.path")
                        }.buttonStyle(PrimaryAction()).disabled(!bracelet.canPreview).accessibilityIdentifier("test-vibration")
                    }.padding(.vertical, 8)
                }.listRowBackground(SmartifyStyle.surface)
                Section {
                    Button("Disconnect") { bracelet.disconnect() }.accessibilityIdentifier("disconnect")
                }.listRowBackground(SmartifyStyle.surface)
            } else if bracelet.outcome == .unconfirmed {
                Section { Text(bracelet.previewMessage).font(.subheadline) }.listRowBackground(SmartifyStyle.surface)
            }
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .foregroundStyle(SmartifyStyle.text).navigationTitle("Devices")
    }
}
