import Foundation

public enum AlertSettingsUUID {
    public static let control = "19B20009-E8F2-537E-4F6C-D104768A1214"
    public static let status = "19B2000A-E8F2-537E-4F6C-D104768A1214"
    public static let data = "19B2000B-E8F2-537E-4F6C-D104768A1214"
}

public enum AlertSettingsError: Error, LocalizedError, Equatable {
    case invalid, busy, storage, full, unauthorized, missing, timedOut
    public var errorDescription: String? {
        switch self {
        case .invalid: "Bracelet settings could not be read. Reconnect to try again."
        case .busy: "Wait for the current bracelet request to finish."
        case .storage: "Couldn't save. Try again."
        case .full: "This bracelet can mute up to 16 apps. Enable one to mute another."
        case .unauthorized: "Pair your iPhone to manage bracelet alerts."
        case .missing: "The app list changed. Refresh to try again."
        case .timedOut: "Settings were not confirmed. Reconnect to try again."
        }
    }
}

public struct AlertSettingsStatus: Equatable, Sendable {
    public let operation: UInt8
    public let requestID: UInt32
    public let result: UInt8
    public let callsAllowed: Bool
    public let sourceMask: UInt8
    public let catalogCount: Int
    public let blockedCount: Int
    public let catalogRevision: UInt32
    public let policyRevision: UInt32
    public static func decode(_ data: Data) throws -> Self {
        let b=Array(data)
        guard b.count==20, b[0]==1, b[1]<=8, b[6]<=7, b[7]<=1, b[8]<=4, b[9]<=16,
              b[18]&0xf0==0, b[19]==0, (b[1]==0) == (read(b,2,4)==0) else { throw AlertSettingsError.invalid }
        return .init(operation:b[1],requestID:UInt32(read(b,2,4)),result:b[6],callsAllowed:b[7]==1,sourceMask:b[18],
                     catalogCount:Int(b[8]),blockedCount:Int(b[9]),catalogRevision:UInt32(read(b,10,4)),policyRevision:UInt32(read(b,14,4)))
    }
    public var error: AlertSettingsError? {
        switch result { case 1: .invalid; case 2: .busy; case 3: .storage; case 4: .full; case 5: .unauthorized; case 6: .missing; default: nil }
    }
}

public struct AlertAppRecord: Codable, Equatable, Sendable, Identifiable {
    public let identifier: String
    public let name: String
    public let allowed: Bool
    public var id: String { identifier }
    public init(identifier:String,name:String,allowed:Bool) { self.identifier=identifier; self.name=name; self.allowed=allowed }
    public static func decode(_ data: Data) throws -> Self {
        let b=Array(data)
        guard b.count>=6 else { throw AlertSettingsError.invalid }
        let idCount=Int(read(b,0,2)), nameCount=Int(read(b,2,2))
        guard (1...255).contains(idCount), nameCount<=80, b[4]<=1, b.count==5+idCount+nameCount,
              let id=String(bytes:b[5..<5+idCount],encoding:.utf8), validIdentifier(id),
              let name=String(bytes:b[(5+idCount)...],encoding:.utf8), !name.utf8.contains(0) else { throw AlertSettingsError.invalid }
        return .init(identifier:id,name:name,allowed:b[4]==1)
    }
}

public enum AlertSettingsRequest: Equatable, Sendable {
    case snapshot, setCalls(Bool), setApp(String,Bool), setSources(UInt8)
}
public struct AlertSettingsOutput: Equatable, Sendable {
    public let request: AlertSettingsRequest
    public let status: AlertSettingsStatus
    public let apps: [AlertAppRecord]
    public let blocked: [AlertAppRecord]
    public let needsRefresh: Bool
    public init(request:AlertSettingsRequest,status:AlertSettingsStatus,apps:[AlertAppRecord]=[],blocked:[AlertAppRecord]=[],needsRefresh:Bool=false) {
        self.request=request; self.status=status; self.apps=apps; self.blocked=blocked; self.needsRefresh=needsRefresh
    }
}
public enum AlertSettingsAction: Equatable, Sendable {
    case none, write(Data), readStatus, readData, completed(AlertSettingsOutput)
}

/// One settings job owns the control/status/data exchange until completion or cancellation.
public struct AlertSettingsTransaction: Sendable {
    public private(set) var active=false
    private var nextID: UInt32=0
    private var request: AlertSettingsRequest = .snapshot
    private var current=Data()
    private var acknowledgedWrite=false
    private var matchingStatus: AlertSettingsStatus?
    private var latest: AlertSettingsStatus?
    private var deadline: TimeInterval=0
    private var appBytes: [UInt8]=[]
    private var appOffset=0
    private var readingBlocked=true
    private var index=0
    private var offset=0
    private var total=0
    private var record=Data()
    private var apps:[AlertAppRecord]=[]
    private var blocked:[AlertAppRecord]=[]
    private var startCatalog:UInt32=0
    private var startPolicy:UInt32=0
    private var catalogCount=0
    private var blockedCount=0
    private var restarted=false
    private var awaitingData=false
    public init() {}
    public mutating func cancel() { active=false; current=Data(); matchingStatus=nil; awaitingData=false }

    public mutating func begin(_ request:AlertSettingsRequest,status:AlertSettingsStatus,now:TimeInterval) throws -> AlertSettingsAction {
        guard !active else { throw AlertSettingsError.busy }
        if case .setApp(let id,_) = request, !validIdentifier(id) { throw AlertSettingsError.invalid }
        self.request=request; latest=status; active=true; deadline=now+20; restarted=false; apps=[]; blocked=[]
        switch request {
        case .setSources(let mask):
            guard mask&0xf0==0 else { cancel(); throw AlertSettingsError.invalid }
            return try send(8,[mask])
        case .snapshot: return try startSnapshot(status)
        case .setCalls(let allowed): return try send(4,[allowed ? 1:0])
        case .setApp(let id,let allowed):
            appBytes=Array(id.utf8); appOffset=0
            return try send(5,[allowed ? 1:0,UInt8(appBytes.count),0])
        }
    }
    public mutating func expire(now:TimeInterval) throws {
        if active, now>=deadline { cancel(); throw AlertSettingsError.timedOut }
    }
    public mutating func acknowledged(now:TimeInterval) throws -> AlertSettingsAction {
        try expire(now:now); guard active else { return .none }
        acknowledgedWrite=true
        if let status=matchingStatus, status.result != 7 { return try advance(status) }
        return .readStatus
    }
    public mutating func receiveStatus(_ data:Data,now:TimeInterval) throws -> AlertSettingsAction {
        try expire(now:now); guard active else { return .none }
        let status=try AlertSettingsStatus.decode(data)
        guard current.count==20, status.requestID==UInt32(read(Array(current),2,4)), status.operation==current[1] else { return .none }
        latest=status; matchingStatus=status
        guard acknowledgedWrite, status.result != 7, !awaitingData else { return .none }
        return try advance(status)
    }
    public mutating func receiveData(_ data:Data,now:TimeInterval) throws -> AlertSettingsAction {
        try expire(now:now); guard active, awaitingData, let status=latest else { throw AlertSettingsError.invalid }
        if let restart=try restartChangedSnapshot(status) { return restart }
        let b=Array(data)
        guard b.count==20, b[0]==1, UInt32(read(b,2,4))==status.requestID else { throw AlertSettingsError.invalid }
        let count=Int(b[1]), size=Int(read(b,6,2))
        guard (6...340).contains(size), count==min(12,size-offset), count>0,
              b[(8+count)...].allSatisfy({ $0==0 }), total==0 || total==size else { throw AlertSettingsError.invalid }
        total=size; record.append(contentsOf:b[8..<8+count]); offset+=count; awaitingData=false
        if offset<size { return try send(3,le16(offset)) }
        let item=try AlertAppRecord.decode(record)
        if readingBlocked {
            guard !item.allowed, !blocked.contains(where:{$0.identifier==item.identifier}) else { throw AlertSettingsError.invalid }
            blocked.append(item)
        } else {
            guard !apps.contains(where:{$0.identifier==item.identifier}) else { throw AlertSettingsError.invalid }
            apps.append(item)
        }
        index+=1
        return try nextRecord()
    }
    private mutating func startSnapshot(_ status:AlertSettingsStatus) throws -> AlertSettingsAction {
        startCatalog=status.catalogRevision; startPolicy=status.policyRevision
        catalogCount=status.catalogCount; blockedCount=status.blockedCount
        apps=[]; blocked=[]; readingBlocked=true; index=0
        return try nextRecord()
    }
    private mutating func nextRecord() throws -> AlertSettingsAction {
        guard let status=latest else { throw AlertSettingsError.invalid }
        if readingBlocked, index>=blockedCount { readingBlocked=false; index=0 }
        if !readingBlocked, index>=catalogCount {
            let changed=startCatalog != status.catalogRevision || startPolicy != status.policyRevision
            if changed, !restarted { restarted=true; return try startSnapshot(status) }
            return finish(status,needsRefresh:changed)
        }
        record=Data(); offset=0; total=0
        return try send(readingBlocked ? 2:1,le16(index))
    }
    private mutating func advance(_ status:AlertSettingsStatus) throws -> AlertSettingsAction {
        if let restart=try restartChangedSnapshot(status) { return restart }
        if let error=status.error { cancel(); throw error }
        switch current[1] {
        case 1,2,3: awaitingData=true; return .readData
        case 4:
            guard case .setCalls(let desired)=request, status.callsAllowed==desired else { cancel(); throw AlertSettingsError.invalid }
            return finish(status)
        case 8:
            guard case .setSources(let desired)=request, status.sourceMask==desired else { cancel(); throw AlertSettingsError.invalid }
            return finish(status)
        case 7: return finish(status)
        case 5,6:
            if appOffset>=appBytes.count { return try send(7,[]) }
            let end=min(appOffset+12,appBytes.count)
            let arguments=le16(appOffset)+Array(appBytes[appOffset..<end]); appOffset=end
            return try send(6,arguments)
        default: throw AlertSettingsError.invalid
        }
    }
    private mutating func restartChangedSnapshot(_ status:AlertSettingsStatus) throws -> AlertSettingsAction? {
        guard request == .snapshot, startCatalog != status.catalogRevision || startPolicy != status.policyRevision else { return nil }
        // Catalog indices may move between reads; discard the mixed snapshot before validating a duplicate or missing record.
        if restarted { return finish(status,needsRefresh:true) }
        restarted=true
        return try startSnapshot(status)
    }
    private mutating func send(_ operation:UInt8,_ arguments:[UInt8]) throws -> AlertSettingsAction {
        guard nextID<UInt32.max, arguments.count<=14 else { cancel(); throw AlertSettingsError.invalid }
        nextID+=1
        var bytes=[UInt8](repeating:0,count:20); bytes[0]=1; bytes[1]=operation
        for i in 0..<4 { bytes[2+i]=UInt8(truncatingIfNeeded:nextID>>(i*8)) }
        bytes.replaceSubrange(6..<6+arguments.count,with:arguments)
        current=Data(bytes); acknowledgedWrite=false; matchingStatus=nil; awaitingData=false
        return .write(current)
    }
    private mutating func finish(_ status:AlertSettingsStatus,needsRefresh:Bool=false) -> AlertSettingsAction {
        active=false
        return .completed(.init(request:request,status:status,apps:apps,blocked:blocked,needsRefresh:needsRefresh))
    }
}

public enum BraceletAlertSource: UInt8, CaseIterable, Sendable, Identifiable {
    case doorbell=1, sound=2, fire=4, alarm=8
    public var id:UInt8 { rawValue }
    public var title:String {
        switch self { case .doorbell:"Doorbell"; case .sound:"Sound detected"; case .fire:"Fire alarm"; case .alarm:"Smartify alarms" }
    }
}

public struct AlertPreferences: Codable, Equatable, Sendable {
    public var callsAllowed=true
    public var sourceMask:UInt8=15
    public var pendingSources=false
    public var apps:[String:String]=[:]
    public var muted:Set<String>=[]
    public var pendingCalls=false
    public var pendingApps:Set<String>=[]
    public init() {}
    private enum CodingKeys:String,CodingKey { case callsAllowed,sourceMask,pendingSources,apps,muted,pendingCalls,pendingApps }
    public init(from decoder:Decoder) throws {
        let values=try decoder.container(keyedBy:CodingKeys.self)
        callsAllowed=try values.decode(Bool.self,forKey:.callsAllowed)
        sourceMask=try values.decodeIfPresent(UInt8.self,forKey:.sourceMask) ?? 15
        pendingSources=try values.decodeIfPresent(Bool.self,forKey:.pendingSources) ?? false
        apps=try values.decode([String:String].self,forKey:.apps)
        muted=try values.decode(Set<String>.self,forKey:.muted)
        pendingCalls=try values.decode(Bool.self,forKey:.pendingCalls)
        pendingApps=try values.decode(Set<String>.self,forKey:.pendingApps)
        guard sourceMask&0xf0==0 else { throw AlertSettingsError.invalid }
    }
    public var pending:Bool { pendingCalls || pendingSources || !pendingApps.isEmpty }
    public func allowed(_ source:BraceletAlertSource)->Bool { sourceMask & source.rawValue != 0 }
    public mutating func setSource(_ source:BraceletAlertSource,allowed:Bool) {
        if allowed { sourceMask |= source.rawValue } else { sourceMask &= ~source.rawValue }
        pendingSources=true
    }
    public func allowed(_ identifier:String)->Bool { !muted.contains(identifier) }
    public mutating func setCalls(_ value:Bool) { callsAllowed=value; pendingCalls=true }
    public mutating func setApp(_ identifier:String,allowed:Bool) {
        if allowed { muted.remove(identifier) } else { muted.insert(identifier) }
        pendingApps.insert(identifier)
    }
    public mutating func merge(callsAllowed:Bool,sourceMask:UInt8=15,blocked:Set<String>,apps:[AlertAppRecord]) {
        if !pendingCalls { self.callsAllowed=callsAllowed }
        if !pendingSources { self.sourceMask=sourceMask }
        for item in apps {
            if !item.name.isEmpty || self.apps[item.identifier]==nil { self.apps[item.identifier]=item.name.isEmpty ? item.identifier:item.name }
        }
        for id in blocked where self.apps[id]==nil { self.apps[id]=id }
        for id in Set(self.apps.keys).union(muted).union(blocked) where !pendingApps.contains(id) {
            if blocked.contains(id) { muted.insert(id) } else { muted.remove(id) }
        }
    }
    public mutating func confirm(_ request:AlertSettingsRequest) {
        switch request {
        case .setCalls(let value): if value==callsAllowed { pendingCalls=false }
        case .setApp(let id,let value): if value==allowed(id) { pendingApps.remove(id) }
        case .setSources(let mask): if mask==sourceMask { pendingSources=false }
        case .snapshot: break
        }
    }
    public var nextEdit:AlertSettingsRequest? {
        if pendingSources { return .setSources(sourceMask) }
        if pendingCalls { return .setCalls(callsAllowed) }
        // Free blocked-list capacity before adding new muted apps.
        let ids=pendingApps.sorted { allowed($0) != allowed($1) ? allowed($0):$0<$1 }
        return ids.first.map { .setApp($0,allowed($0)) }
    }
}
public struct AlertPreferencesArchive: Codable, Equatable, Sendable {
    public var devices:[String:AlertPreferences]=[:]
    public var selectedSource:String?
    public var supportedSources:Set<String>=[]
    public init() {}
    private enum CodingKeys:String,CodingKey { case devices,selectedSource,supportedSources }
    public init(from decoder:Decoder) throws {
        let values=try decoder.container(keyedBy:CodingKeys.self)
        devices=try values.decode([String:AlertPreferences].self,forKey:.devices)
        selectedSource=try values.decodeIfPresent(String.self,forKey:.selectedSource)
        supportedSources=try values.decodeIfPresent(Set<String>.self,forKey:.supportedSources) ?? []
    }
}

public struct AlertPreferencesFile {
    public let url:URL
    public init(url:URL) { self.url=url }
    public func load() throws -> AlertPreferencesArchive {
        guard FileManager.default.fileExists(atPath:url.path) else { return .init() }
        let archive=try JSONDecoder().decode(AlertPreferencesArchive.self,from:Data(contentsOf:url))
        for preferences in archive.devices.values {
            guard preferences.apps.keys.allSatisfy(validIdentifier), preferences.muted.allSatisfy(validIdentifier),
                  preferences.pendingApps.allSatisfy(validIdentifier) else { throw AlertSettingsError.invalid }
        }
        return archive
    }
    public func save(_ archive:AlertPreferencesArchive) throws {
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(archive).write(to:url,options:.atomic)
    }
}

private func validIdentifier(_ value:String)->Bool { (1...255).contains(value.utf8.count) && !value.utf8.contains(0) }
private func read(_ b:[UInt8],_ at:Int,_ count:Int)->UInt64 { (0..<count).reduce(0) { $0 | UInt64(b[at+$1]) << (8*$1) } }
private func le16(_ value:Int)->[UInt8] { [UInt8(truncatingIfNeeded:value),UInt8(truncatingIfNeeded:value>>8)] }

/// Keep catalog refresh work pending while the store sends its queued preference edits.
public struct AlertSettingsRefreshQueue: Sendable {
    public init() {}
    public var pending = false
    public var retryBudget = 1
    public mutating func beginUserEdit() { retryBudget=1 }

    public func canSchedule(transactionActive: Bool, alreadyScheduled: Bool) -> Bool {
        pending && retryBudget > 0 && !transactionActive && !alreadyScheduled
    }
    public mutating func beginRetry(channelIdle: Bool, transactionActive: Bool) -> Bool {
        guard channelIdle, canSchedule(transactionActive:transactionActive,alreadyScheduled:false) else { return false }
        retryBudget -= 1
        return true
    }
}
