import Foundation

public struct SavedEvent: Codable, Equatable, Identifiable, Sendable {
    public let boot: UInt64
    public let sequence: UInt32
    public let source: UInt32
    public let sourceEventID: UInt32
    public let kind: AlertKind
    public let outcome: AlertOutcome
    public let occurredAt: Date
    public var id: String { "\(boot):\(sequence)" }
}
public struct DeviceHistory: Codable, Equatable, Sendable {
    public let source: UInt32
    public var boot: UInt64
    public var newest: UInt32
    public var receiver: ReceiverState
    public var syncedAt: Date
    public var historyGap: Bool
    public var events: [SavedEvent]
}
public struct EventHistory: Codable, Equatable, Sendable {
    public private(set) var devices: [DeviceHistory]=[]
    public init() {}
    public func device(_ source:UInt32) -> DeviceHistory? { devices.first { $0.source == source } }
    public mutating func merge(source:UInt32, snapshot:SyncSnapshot, events:[BraceletEvent], capturedAt:Date) throws {
        guard source != 0, events.count == snapshot.count, capturedAt.timeIntervalSince1970.isFinite,
              events.enumerated().allSatisfy({ $0.element.sequence == snapshot.oldest + UInt32($0.offset) }) else { throw SyncError.invalidData }
        let previous=device(source)
        if let previous, previous.boot == snapshot.boot, previous.newest > snapshot.newest { throw SyncError.outOfOrder }
        var saved=previous?.events ?? []
        var keys=Set(saved.map(\.id))
        for event in events {
            let item=SavedEvent(boot:snapshot.boot,sequence:event.sequence,source:event.source,sourceEventID:event.sourceEventID,
                                kind:event.kind,outcome:event.outcome,occurredAt:capturedAt.addingTimeInterval(-Double(event.ageSeconds)))
            if let existing=saved.first(where:{ $0.id == item.id }) {
                guard existing.source == item.source, existing.sourceEventID == item.sourceEventID,
                      existing.kind == item.kind, existing.outcome == item.outcome else { throw SyncError.invalidData }
            }
            if keys.insert(item.id).inserted { saved.insert(item,at:0) }
        }
        saved=Array(saved.prefix(200))
        let reboot=previous.map { $0.boot != snapshot.boot } ?? false
        let missed: Bool
        if let previous, !reboot { missed=snapshot.oldest > previous.newest && snapshot.oldest-previous.newest > 1 }
        else { missed=snapshot.oldest > 1 }
        let updated=DeviceHistory(source:source,boot:snapshot.boot,newest:snapshot.newest,receiver:snapshot.receiver,
                                  syncedAt:capturedAt,historyGap:(previous?.historyGap ?? false) || reboot || missed || snapshot.flags & 2 != 0,events:saved)
        devices.removeAll { $0.source == source }; devices.insert(updated,at:0)
        devices=Array(devices.prefix(8))
    }
    public func validate() throws {
        guard devices.count <= 8, Set(devices.map(\.source)).count == devices.count else { throw SyncError.invalidHistory }
        for d in devices {
            guard d.source != 0, d.boot != 0, d.syncedAt.timeIntervalSince1970.isFinite, d.events.count <= 200,
                  Set(d.events.map(\.id)).count == d.events.count,
                  d.events.allSatisfy({ $0.boot != 0 && $0.sequence != 0 && $0.source != 0 && $0.sourceEventID != 0 && $0.occurredAt.timeIntervalSince1970.isFinite }) else { throw SyncError.invalidHistory }
        }
    }
}
public struct EventHistoryFile {
    public let url: URL
    public init(url:URL) { self.url=url }
    public func load() throws -> EventHistory {
        guard FileManager.default.fileExists(atPath:url.path) else { return EventHistory() }
        let attributes=try FileManager.default.attributesOfItem(atPath:url.path)
        guard (attributes[.size] as? NSNumber)?.intValue ?? Int.max <= 2_000_000 else { throw SyncError.invalidHistory }
        let history=try JSONDecoder().decode(EventHistory.self,from:Data(contentsOf:url))
        try history.validate(); return history
    }
    public func save(_ history:EventHistory) throws {
        try history.validate()
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        let data=try JSONEncoder().encode(history)
        try data.write(to:url,options:.atomic)
    }
}
