import SwiftUI

enum BraceletDestination: Hashable {
    case details, signal
}

struct DevicesView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @State private var firmwareHelp = false
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        if bracelet.working { ProgressView().tint(SmartifyStyle.moon) }
                        else { Image(systemName: "applewatch").foregroundStyle(SmartifyStyle.silver) }
                        Text(bracelet.connectionTitle).font(.headline).accessibilityIdentifier("connection-status")
                    }
                    if !bracelet.isReady, !bracelet.message.isEmpty {
                        Text(bracelet.message).font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                    }
                    if bracelet.phase == .firmwareUpdate {
                        Button { firmwareHelp = true } label: {
                            Label("Update instructions",systemImage:"arrow.up.document").frame(minHeight:44)
                        }.buttonStyle(TextAction()).accessibilityIdentifier("firmware-help")
                        Button("Scan again") { bracelet.scan() }
                            .frame(minHeight:44).accessibilityIdentifier("scan-button")
                    } else if !bracelet.isReady {
                        Button {
                            if bracelet.working { bracelet.disconnect() } else { bracelet.scan() }
                        } label: {
                            Label(bracelet.working ? "Cancel" : "Scan for bracelet",systemImage:bracelet.working ? "xmark.circle" : "dot.radiowaves.left.and.right")
                                .font(.body.weight(.medium)).frame(minHeight:44)
                        }.buttonStyle(TextAction()).accessibilityIdentifier("scan-button")
                    }
                }.fixedSize(horizontal: false, vertical: true).padding(.vertical, 8)
            }.listRowBackground(SmartifyStyle.surface)
            if !bracelet.candidates.isEmpty {
                Section("Nearby") {
                    ForEach(bracelet.candidates) { candidate in
                        Button { bracelet.connect(candidate) } label: {
                            HStack(spacing:14) {
                                Image(systemName:"applewatch").font(.title2).foregroundStyle(SmartifyStyle.silver)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(candidate.name).foregroundStyle(SmartifyStyle.text)
                                    Text("ID ending \(candidate.id.uuidString.suffix(4))")
                                        .font(.caption).foregroundStyle(SmartifyStyle.silver)
                                }
                                Spacer()
                                Text("Connect").font(.subheadline.weight(.medium)).foregroundStyle(SmartifyStyle.moon)
                            }.frame(minHeight:44).contentShape(Rectangle())
                        }.disabled(bracelet.phase == .connecting).accessibilityIdentifier("connect-candidate")
                    }.listRowBackground(SmartifyStyle.surface)
                }
            }
            if bracelet.isPrototype, bracelet.isReady {
                Section {
                    Text("Prototype bracelet").font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                    Button { bracelet.preview() } label: {
                        Label(bracelet.pending ? "Sending…" : "Test vibration",systemImage:"waveform.path").frame(minHeight:44)
                    }.disabled(!bracelet.canPreview).accessibilityIdentifier("test-vibration")
                    if bracelet.outcome != .idle {
                        Text(bracelet.previewMessage).font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                            .accessibilityIdentifier("preview-status")
                    }
                    Button("Disconnect") { bracelet.disconnect() }.frame(minHeight:44).accessibilityIdentifier("disconnect")
                } footer: {
                    Text("Vibration runs for 5 seconds. Event sync and phone notifications need updated bracelet firmware.")
                }.listRowBackground(SmartifyStyle.surface)
            } else if let device = bracelet.device, bracelet.isReady {
                Section {
                    Button { bracelet.refresh() } label: {
                        Label(bracelet.syncing ? "Syncing…" : (bracelet.syncAvailable ? "Sync now" : "Refresh"),
                              systemImage: "arrow.triangle.2.circlepath").frame(minHeight: 44)
                    }.disabled(bracelet.pending || bracelet.syncing).accessibilityIdentifier("sync-button")
                    Button { bracelet.preview() } label: {
                        Label(bracelet.pending ? "Sending…" : "Test vibration", systemImage: "waveform.path")
                            .frame(minHeight: 44)
                    }.disabled(!bracelet.canPreview).accessibilityIdentifier("test-vibration")
                    if bracelet.outcome != .idle || !device.canPreview {
                        Text(device.canPreview ? bracelet.previewMessage : "To test vibration, use compatible firmware and turn on Setup mode.")
                            .font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                            .accessibilityIdentifier("preview-status")
                    }
                    Button("Disconnect") { bracelet.disconnect() }
                        .frame(minHeight: 44).accessibilityIdentifier("disconnect")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if bracelet.syncing { Text("Syncing events…") }
                        else if let failure = bracelet.syncFailure { Text(failure) }
                        else if bracelet.syncedThisConnection, let saved = bracelet.savedHistory {
                            LastSyncView(date: saved.syncedAt).accessibilityIdentifier("device-last-sync")
                        } else { Text(bracelet.syncMessage) }
                    }
                }.listRowBackground(SmartifyStyle.surface)
            } else if bracelet.outcome == .unconfirmed {
                Section { Text(bracelet.previewMessage).font(.subheadline) }.listRowBackground(SmartifyStyle.surface)
            }
            Section {
                NavigationLink(value: BraceletDestination.details) {
                    Label("Device details", systemImage: "info.circle").frame(minHeight: 44)
                }.accessibilityIdentifier("device-details")
            }.listRowBackground(SmartifyStyle.surface)
            Section("Experiments") {
                NavigationLink(value: BraceletDestination.signal) {
                    HStack {
                        Label("Find signal", systemImage: "dot.radiowaves.left.and.right")
                        Spacer()
                        Text("Demo").font(.caption).foregroundStyle(SmartifyStyle.silver)
                    }.frame(minHeight: 44)
                }.accessibilityIdentifier("find-signal")
            }.listRowBackground(SmartifyStyle.surface)
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .foregroundStyle(SmartifyStyle.text).navigationTitle("Bracelet")
            .sheet(isPresented:$firmwareHelp) {
                FirmwareUpdateView {
                    firmwareHelp=false
                    bracelet.scan()
                }
            }
            .navigationDestination(for: BraceletDestination.self) { destination in
                switch destination {
                case .details: DeviceDetailsView()
                case .signal: FindSignalView()
                }
            }
    }
}

private struct FirmwareUpdateView: View {
    @Environment(\.dismiss) private var dismiss
    let scan: () -> Void
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Install the matching Smartify firmware using a computer.")
                    Label("Connect the bracelet to your computer with USB.",systemImage:"1.circle")
                    Label("Follow the firmware guide to upload the update and open Setup mode.",systemImage:"2.circle")
                    Label("Keep your bracelet nearby, then scan again.",systemImage:"3.circle")
                }.listRowBackground(SmartifyStyle.surface)
                Section {
                    Link("Firmware guide",destination:URL(string:"https://github.com/KenSu2003/Smartify/blob/feat/shared-platform-demo/firmware/SmartifyBracelet/README.md#upload-and-connect")!)
                        .frame(minHeight:44)
                    Button("Scan again",action:scan).frame(minHeight:44).accessibilityIdentifier("firmware-rescan")
                }.listRowBackground(SmartifyStyle.surface)
            }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
                .foregroundStyle(SmartifyStyle.text).navigationTitle("Update bracelet").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct DeviceDetailsView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @State private var explorer = false
    var body: some View {
        List {
            Section {
                Button { explorer = true } label: {
                    VStack(spacing: 0) {
                        Image("BraceletHero").resizable().scaledToFit().frame(height: 170).accessibilityHidden(true)
                        Label("Explore in 3D", systemImage: "arrow.up.right")
                            .font(.body.weight(.medium)).frame(minHeight: 44)
                    }.frame(maxWidth: .infinity)
                }.buttonStyle(.plain).accessibilityLabel("Explore bracelet in 3D")
            }.listRowBackground(SmartifyStyle.surface)
            Section {
                NavigationLink { BraceletAlertsView() } label: {
                    Label("Bracelet alerts",systemImage:"bell.badge")
                }.accessibilityIdentifier("device-alert-settings")
            }.listRowBackground(SmartifyStyle.surface)
            Section("Device information") {
                if bracelet.isPrototype, bracelet.isReady {
                    LabeledContent("Name",value:bracelet.deviceName)
                    LabeledContent("Firmware",value:"Prototype")
                    Text("Supports vibration tests. Device information and event sync require updated firmware.")
                        .foregroundStyle(SmartifyStyle.silver)
                } else if let device = bracelet.device, bracelet.isReady {
                    LabeledContent("Name", value: bracelet.deviceName)
                    LabeledContent("Device ID", value: device.sourceLabel).accessibilityIdentifier("device-id")
                    LabeledContent("Mode", value: device.mode.label)
                    LabeledContent("Protocol", value: "1")
                    LabeledContent("Pattern version", value: String(device.patternVersion))
                    LabeledContent("Concurrent reception", value: device.concurrentAlerts ? "Verified" : "Needs hardware test")
                } else {
                    Text("Connect your bracelet to view its information.").foregroundStyle(SmartifyStyle.silver)
                }
            }.listRowBackground(SmartifyStyle.surface)
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .foregroundStyle(SmartifyStyle.text).navigationTitle("Device details").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $explorer) { ExplorerView() }
    }
}
