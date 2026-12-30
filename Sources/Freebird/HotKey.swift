import AppKit
import Carbon.HIToolbox

/// A hold-to-talk key that works in every app. Needs no extra permission.
final class HotKey {
    enum Choice: String, CaseIterable {
        case controlSpace, controlOptionSpace, optionSpace
        var label: String {
            switch self {
            case .controlSpace: return "Control + Space"
            case .controlOptionSpace: return "Control + Option + Space"
            case .optionSpace: return "Option + Space"
            }
        }
        var flags: Int {
            switch self {
            case .controlSpace: return controlKey
            case .controlOptionSpace: return controlKey | optionKey
            case .optionSpace: return optionKey
            }
        }
    }
    var onDown: (() -> Void)?, onUp: (() -> Void)?
    private var ref: EventHotKeyRef?, handler: EventHandlerRef?

    init() {
        var kinds = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetApplicationEventTarget(), { _, e, me in
            let key = Unmanaged<HotKey>.fromOpaque(me!).takeUnretainedValue()
            if GetEventKind(e) == UInt32(kEventHotKeyPressed) { key.onDown?() } else { key.onUp?() }
            return noErr
        }, 2, &kinds, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
    @discardableResult
    func use(_ c: Choice) -> Bool {
        if let ref { UnregisterEventHotKey(ref); self.ref = nil }
        return RegisterEventHotKey(UInt32(kVK_Space), UInt32(c.flags), EventHotKeyID(signature: 0x47424459, id: 1), GetApplicationEventTarget(), 0, &ref) == noErr
    }
}
