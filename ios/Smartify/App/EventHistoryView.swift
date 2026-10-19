import SwiftUI
import SmartifyCore

struct EventSummaryView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    let showHistory: () -> Void
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Text(bracelet.receiverTitle).font(.headline)
            if bracelet.syncing {
                Label("Syncing events…",systemImage:"arrow.triangle.2.circlepath").font(.subheadline)
            } else if let saved=bracelet.savedHistory {
                LastSyncView(date: saved.syncedAt).accessibilityIdentifier("last-sync")
                if !bracelet.isReady {
                    Text(saved.receiver.label).font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                }
                if saved.events.isEmpty {
                    Text("No events yet.").font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                } else {
                    ForEach(Array(saved.events.prefix(3))) { event in EventRow(event:event) }
                    Button("View history",action:showHistory).font(.subheadline)
                        .frame(minHeight:44).accessibilityIdentifier("event-history")
                }
                if saved.historyGap { Text("Some earlier events are unavailable.").font(.caption).foregroundStyle(SmartifyStyle.silver) }
            } else {
                Text(bracelet.syncMessage).font(.subheadline).foregroundStyle(SmartifyStyle.silver)
            }
            if bracelet.isReady && !bracelet.syncAvailable && bracelet.savedHistory != nil {
                Text(bracelet.syncMessage).font(.caption).foregroundStyle(SmartifyStyle.silver)
            }
            if let failure=bracelet.syncFailure, bracelet.savedHistory != nil {
                Text(failure).font(.caption).foregroundStyle(SmartifyStyle.silver)
            }
            if let message=bracelet.storageMessage {
                Text(message).font(.caption).foregroundStyle(SmartifyStyle.silver)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,4)
    }
}
struct LastSyncView: View {
    let date: Date
    var body: some View {
        (Text("Last synced ") + Text(date, style: .relative) + Text(" ago"))
            .font(.caption).foregroundStyle(SmartifyStyle.silver)
            .accessibilityLabel("Last synced")
            .accessibilityValue(date.formatted(Date.FormatStyle(date: .abbreviated, time: .standard).locale(Locale(identifier: "en_US"))))
    }
}
struct EventRow: View {
    let event: SavedEvent
    var body: some View {
        HStack(alignment:.top,spacing:12) {
            Image(systemName:event.kind.symbol).frame(width:20).foregroundStyle(SmartifyStyle.silver).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:4) {
                Text(event.kind.label).font(.subheadline.weight(.medium))
                Text(event.outcome.label).font(.caption).foregroundStyle(SmartifyStyle.silver)
                (Text("About ") + Text(event.occurredAt,style:.relative) + Text(" ago"))
                    .font(.caption).foregroundStyle(SmartifyStyle.silver)
            }
        }.accessibilityElement(children:.combine)
    }
}
struct EventHistoryView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                if let saved=bracelet.savedHistory {
                    Section {
                        ForEach(saved.events) { event in EventRow(event:event).padding(.vertical,4) }
                    } footer: {
                        Text("Times are approximate.")
                    }.listRowBackground(SmartifyStyle.surface)
                    if saved.historyGap {
                        Section { Text("Some earlier events are unavailable.").font(.footnote) }
                            .listRowBackground(SmartifyStyle.surface)
                    }
                }
            }.safeAreaInset(edge:.top,spacing:0) {
                if bracelet.simulated { SimulationLabel().accessibilityIdentifier("history-simulation-label") }
            }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
                .foregroundStyle(SmartifyStyle.text).navigationTitle("History").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } } }
        }.preferredColorScheme(.dark)
    }
}
