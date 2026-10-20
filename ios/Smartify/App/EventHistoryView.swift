import SwiftUI
import SmartifyCore

struct EventSummaryView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    let showHistory: () -> Void
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("Recent events").font(.title3.weight(.semibold))
                Spacer()
                Button("See all",action:showHistory).font(.subheadline)
                    .frame(minHeight:44).accessibilityIdentifier("event-history")
            }
            if bracelet.syncing {
                Label("Syncing events…",systemImage:"arrow.triangle.2.circlepath").font(.subheadline)
            } else if let saved=bracelet.savedHistory {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bracelet.receiverTitle).font(.subheadline).foregroundStyle(SmartifyStyle.silver)
                    if !bracelet.isReady {
                        Text(saved.receiver.label).font(.caption).foregroundStyle(SmartifyStyle.silver)
                    }
                    LastSyncView(date: saved.syncedAt).accessibilityIdentifier("last-sync")
                }
                if saved.events.isEmpty {
                    Text("No events yet.").font(.body).foregroundStyle(SmartifyStyle.silver)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(saved.events.prefix(3))) { event in
                            EventRow(event:event).padding(.vertical, 12)
                            if event.id != saved.events.prefix(3).last?.id {
                                Divider().overlay(SmartifyStyle.silver.opacity(0.12))
                            }
                        }
                    }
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
            Image(systemName:event.kind.symbol).font(.title3).frame(width:28).foregroundStyle(SmartifyStyle.silver).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:4) {
                Text(event.kind.label).font(.body.weight(.medium))
                Text(event.outcome.label).font(.caption).foregroundStyle(SmartifyStyle.silver)
                (Text("About ") + Text(event.occurredAt,style:.relative) + Text(" ago"))
                    .font(.caption).foregroundStyle(SmartifyStyle.silver)
            }
            Spacer(minLength: 0)
        }.fixedSize(horizontal: false, vertical: true).accessibilityElement(children:.combine)
    }
}
struct EventHistoryView: View {
    @EnvironmentObject private var bracelet: BraceletStore
    var body: some View {
        List {
            if bracelet.syncing {
                Section {
                    Label("Syncing events…", systemImage: "arrow.triangle.2.circlepath")
                }.listRowBackground(SmartifyStyle.surface)
            } else if bracelet.isReady && !bracelet.syncAvailable {
                Section {
                    Text(bracelet.syncMessage).foregroundStyle(SmartifyStyle.silver)
                }.listRowBackground(SmartifyStyle.surface)
            }
            if let saved=bracelet.savedHistory {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(bracelet.receiverTitle).font(.subheadline)
                        if !bracelet.isReady {
                            Text(saved.receiver.label).font(.caption).foregroundStyle(SmartifyStyle.silver)
                        }
                        LastSyncView(date: saved.syncedAt)
                    }
                }.listRowBackground(SmartifyStyle.surface)
                if saved.events.isEmpty {
                    Section { Text("No events yet.").foregroundStyle(SmartifyStyle.silver) }
                        .listRowBackground(SmartifyStyle.surface)
                } else {
                    Section {
                        ForEach(saved.events) { event in EventRow(event:event).padding(.vertical,4) }
                    } footer: {
                        Text("Times are approximate.")
                    }.listRowBackground(SmartifyStyle.surface)
                }
                if saved.historyGap {
                    Section { Text("Some earlier events are unavailable.").font(.footnote) }
                        .listRowBackground(SmartifyStyle.surface)
                }
            } else if !bracelet.syncing && !(bracelet.isReady && !bracelet.syncAvailable) {
                Section {
                    Text("Event history").font(.headline)
                    Text(bracelet.isReady ? bracelet.syncMessage : "Connect your bracelet to sync events.")
                        .foregroundStyle(SmartifyStyle.silver)
                }.listRowBackground(SmartifyStyle.surface)
            }
            if let message = bracelet.storageMessage ?? bracelet.syncFailure {
                Section { Text(message).font(.subheadline) }.listRowBackground(SmartifyStyle.surface)
            }
        }.scrollContentBackground(.hidden).background(SmartifyStyle.background)
            .foregroundStyle(SmartifyStyle.text).navigationTitle("History")
    }
}
