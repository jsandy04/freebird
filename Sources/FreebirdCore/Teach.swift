import AppKit

/// Teaching: the bird sits on one spot, they do it themselves, and it notices. Nobody has to say "next."
/// Only looks at where they clicked and whether the box or the page changed. What they type is never kept or written down.
public enum Teach {
    public enum Kind: String, Sendable { case click, type }
    /// What is true at one moment while it waits.
    public struct Moment: Sendable {
        /// Where they clicked since the last moment, if they did, and whether that was in the app they're learning.
        public var click: CGPoint?, inApp = true
        public var spot: CGRect
        /// The thing they were asked to use isn't on the screen anymore, and nothing by its name is either.
        public var gone = false
        /// The box or switch isn't how it was when the step began.
        public var changed = false
        /// Something is in the box.
        public var filled = false
        /// The cursor is still in the box.
        public var inBox = false
        /// Seconds since the box last changed.
        public var still = 0.0
        public init(spot: CGRect) { self.spot = spot }
    }
    public enum Verdict: Equatable, Sendable {
        case waiting, did
        /// They clicked something else. The spot is still there, so just show it again.
        case missed
        /// The screen moved on without that click, so the next step has to start from what is there now.
        case movedOn
    }
    /// How long a box has to be left alone before it counts as finished. Slow typing is still typing.
    public static let pause = 4.0

    public static func judge(_ k: Kind, _ m: Moment) -> Verdict {
        switch k {
        case .click:
            // A little room around it, because the circle is a little bigger than the button.
            if let c = m.click, m.inApp, m.spot.insetBy(dx: -8, dy: -8).contains(c) { return .did }
            if m.changed { return .did }         // a switch they flipped with the keyboard
            if m.gone { return .movedOn }
            return m.click != nil && m.inApp ? .missed : .waiting
        case .type:
            if m.gone { return m.changed ? .did : .movedOn }        // Return took them to the next page
            guard m.changed, m.filled else { return .waiting }
            return !m.inBox || m.still >= pause ? .did : .waiting
        }
    }
}

/// Notices their clicks in other apps while a step is waiting, and stops the moment it is over. macOS only passes along where, and nothing is stopped or changed.
@MainActor
final class ClickWatch {
    private var monitor: Any?, last: CGPoint?
    init() {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] e in
            let p = e.cgEvent?.location ?? CGPoint(x: NSEvent.mouseLocation.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - NSEvent.mouseLocation.y)
            MainActor.assumeIsolated { self?.last = p }
        }
    }
    /// The latest click, once.
    func take() -> CGPoint? { defer { last = nil }; return last }
    func stop() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
}
