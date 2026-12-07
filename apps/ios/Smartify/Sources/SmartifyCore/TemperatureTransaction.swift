import Foundation
public struct TemperatureSaveTransaction: Sendable {
    public enum State: Equatable, Sendable { case idle, awaitingResult, awaitingReadback, confirmed, failed(String) }
    public private(set) var state: State = .idle
    private var source:UInt32=0, requestID:UInt32=0, expectedRevision:UInt32=0
    private var draft:TemperatureDraft?
    private var deadline:TimeInterval=0
    public init() {}
    public mutating func begin(source:UInt32,base:TemperatureConfiguration,draft:TemperatureDraft,requestID:UInt32,now:TimeInterval) -> Data? {
        guard !active,source>0,base.result==0,let packet=draft.command(requestID:requestID,revision:base.revision) else { return nil }
        self.source=source;self.requestID=requestID;expectedRevision=base.revision+1;self.draft=draft;deadline=now+6;state = .awaitingResult;return packet
    }
    public mutating func receive(_ config:TemperatureConfiguration,source:UInt32,readback:Bool,now:TimeInterval) {
        tick(now:now)
        guard active,source==self.source,config.requestID==requestID else { return }
        guard config.result==0 else {
            let errors=["", "Can’t use this setting. Tap refresh.", "Couldn’t save. Tap refresh.", "Settings changed. Tap refresh.", "Connect to the sensor first."]
            state = .failed(errors[Int(config.result)]);return
        }
        guard config.persisted,config.revision==expectedRevision,config.draft==draft else {
            state = .failed("Couldn’t check the save. Tap refresh.");return
        }
        if state == .awaitingResult && !readback { state = .awaitingReadback }
        else if state == .awaitingReadback && readback { state = .confirmed }
    }
    public mutating func tick(now:TimeInterval) {
        if active && now>=deadline { state = .failed("Couldn’t check the save. Tap refresh.") }
    }
    public mutating func disconnected() {
        if active { state = .failed("Disconnected. Tap refresh to check the save.") }
    }
    public var active:Bool { state == .awaitingResult || state == .awaitingReadback }
}
