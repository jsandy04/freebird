import AppKit
import IOKit.ps
import IOKit.pwr_mgt

/// Keeps the Mac on while there is a reason to, and lets it rest again right after.
///
/// Holding the screen on also stops the Mac from ever locking itself, which leaves someone's email open to whoever walks by.
/// So the screen is only held while they are watching or talking. Everything else lets it go dark and lock.
@MainActor
public final class Awake {
    public enum Hold: Equatable, Sendable { case nothing, mac, screen }
    /// When it may keep the Mac on.
    public enum Stay: String, CaseIterable, Sendable { case working, pluggedIn }

    private var hold: NSObjectProtocol?
    public private(set) var now = Hold.nothing
    public var isOn: Bool { now != .nothing }
    private let reason: String
    public init(_ reason: String = "Freebird is in the middle of a job") { self.reason = reason }
    public func set(_ on: Bool) { set(on ? .screen : .nothing) }
    public func set(_ want: Hold) {
        let want = Self.nearlyEmpty ? .nothing : want; guard want != now else { return }
        let old = hold; hold = nil
        if want != .nothing { hold = ProcessInfo.processInfo.beginActivity(options: want == .screen ? [.userInitiated, .idleSystemSleepDisabled, .idleDisplaySleepDisabled] : [.userInitiated, .idleSystemSleepDisabled], reason: reason) }
        if let old { ProcessInfo.processInfo.endActivity(old) }       // the new one first, so there's never a gap to fall asleep in
        now = want
    }
    /// On battery with almost nothing left, saving the Mac matters more than finishing.
    static var nearlyEmpty: Bool {
        guard let i = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let l = IOPSCopyPowerSourcesList(i)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        for s in l { if let d = IOPSGetPowerSourceDescription(i, s)?.takeUnretainedValue() as? [String: Any], d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue, let c = d[kIOPSCurrentCapacityKey] as? Int { return c <= 8 } }
        return false
    }
    /// What is worth keeping the Mac on for, apart from a job on the screen, which holds it by itself.
    /// - talking: the microphone is on or it's reading out loud. Someone who talks for a while doesn't touch the Mac, and a dark screen would cut them off.
    /// - aside: something is being looked up on the side.
    /// - soon: seconds until the next timer, reminder or brief. Less than an hour is worth waiting up for.
    nonisolated public static func need(_ stay: Stay, talking: Bool = false, aside: Bool = false, soon: TimeInterval? = nil, onBattery: Bool, idle: TimeInterval = 0) -> Hold {
        if talking, idle < 1800 { return .screen }
        return aside || soon.map { $0 < 3600 } ?? false || stay == .pluggedIn && !onBattery ? .mac : .nothing
    }
    /// Turns the screen back on for something they asked to be told about.
    public static func lightUp() { var id = IOPMAssertionID(0); IOPMAssertionDeclareUserActivity("Freebird has a reminder" as CFString, kIOPMUserActiveLocal, &id) }
    /// Seconds since anyone touched the keyboard, mouse or trackpad.
    public static var idle: TimeInterval { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) }
    /// The same, without counting the bird's own clicks and typing. If the last touch was the bird's, there's no telling, so it says never.
    public static func touched(notCounting bird: Date) -> TimeInterval { let i = idle; return i > Date().timeIntervalSince(bird) - 0.5 ? .infinity : i }
    public static var isLocked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }
    /// A laptop running on its battery, where someone may be about to close the lid.
    public static var onBattery: Bool { (IOPSGetProvidingPowerSourceType(IOPSCopyPowerSourcesInfo()?.takeRetainedValue())?.takeUnretainedValue() as String?) == kIOPSBatteryPowerValue }
}
