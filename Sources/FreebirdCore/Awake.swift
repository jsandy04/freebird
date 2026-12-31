import AppKit
import IOKit.ps

/// Keeps the Mac and its screen on while there is a job going, and lets it rest again right after.
@MainActor
public final class Awake {
    private var hold: NSObjectProtocol?
    public var isOn: Bool { hold != nil }
    private let reason: String
    public init(_ reason: String = "Freebird is in the middle of a job") { self.reason = reason }
    public func set(_ on: Bool) {
        if on, hold == nil, !Self.nearlyEmpty { hold = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled, .idleDisplaySleepDisabled], reason: reason) }
        else if let h = hold, !on || Self.nearlyEmpty { ProcessInfo.processInfo.endActivity(h); hold = nil }
    }
    /// On battery with almost nothing left, saving the Mac matters more than finishing.
    static var nearlyEmpty: Bool {
        guard let i = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let l = IOPSCopyPowerSourcesList(i)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        for s in l { if let d = IOPSGetPowerSourceDescription(i, s)?.takeUnretainedValue() as? [String: Any], d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue, let c = d[kIOPSCurrentCapacityKey] as? Int { return c <= 8 } }
        return false
    }
    /// Always on while plugged in. On battery, for an hour after they last touched the Mac, so it isn't dead when they come back to it.
    nonisolated public static func stayOn(wanted: Bool, onBattery: Bool, idle: TimeInterval) -> Bool { wanted && (!onBattery || idle < 3600) }
    /// Seconds since anyone touched the keyboard, mouse or trackpad.
    public static var idle: TimeInterval { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) }
    /// The same, without counting the bird's own clicks and typing. If the last touch was the bird's, there's no telling, so it says never.
    public static func touched(notCounting bird: Date) -> TimeInterval { let i = idle; return i > Date().timeIntervalSince(bird) - 0.5 ? .infinity : i }
    public static var isLocked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }
    /// A laptop running on its battery, where someone may be about to close the lid.
    public static var onBattery: Bool { (IOPSGetProvidingPowerSourceType(IOPSCopyPowerSourcesInfo()?.takeRetainedValue())?.takeUnretainedValue() as String?) == kIOPSBatteryPowerValue }
}
