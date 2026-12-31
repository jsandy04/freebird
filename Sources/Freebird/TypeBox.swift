import AppKit
import SwiftUI

/// Where they type. It grows with their words, so they can always see all of them, and only scrolls once it is very long.
/// Return sends. Shift + Return starts a new line. A picture can be pasted with the keyboard or with a right-click.
struct TypeBox: NSViewRepresentable {
    @Binding var text: String
    /// It should have the keyboard, and a number that goes up each time it is asked to take it again.
    let wants: Bool, ask: Int, hint: String
    let onClick: () -> Void, onSend: () -> Void, onEscape: () -> Void
    /// Whether the clipboard holds a picture or file, and taking it.
    let hasPicture: () -> Bool, addPicture: () -> Void
    /// Words pasted while they are talking go beside what they say, so the talking isn't cut off. False if this is ordinary typing.
    var pasteWords: () -> Bool = { false }
    static let font = NSFont.systemFont(ofSize: 17), most = 14, edge: CGFloat = 12.5

    static func tooLong(_ s: String, width: CGFloat) -> Bool { !s.isEmpty && lines(s, width: width) > most }
    static func height(_ s: String, width: CGFloat) -> CGFloat { ceil(line * CGFloat(min(most, lines(s, width: width)))) + edge * 2 }
    static let line = NSLayoutManager().defaultLineHeight(for: font)
    private static func lines(_ s: String, width: CGFloat) -> Int {
        let l = NSLayoutManager(), c = NSTextContainer(size: NSSize(width: max(20, width), height: .greatestFiniteMagnitude)), t = NSTextStorage(string: s, attributes: [.font: font])
        c.lineFragmentPadding = 0; l.addTextContainer(c); t.addLayoutManager(l); l.ensureLayout(for: c)
        return max(1, Int((l.usedRect(for: c).maxY / line).rounded()))
    }
    func sizeThatFits(_ p: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        let w = min(4000, max(60, p.width ?? 220))      // takes all the room it is offered
        return CGSize(width: w, height: Self.height(text, width: w))
    }
    func makeCoordinator() -> Keeper { Keeper(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let store = NSTextStorage(), l = NSLayoutManager(), c = NSTextContainer(size: NSSize(width: 200, height: CGFloat.greatestFiniteMagnitude))
        c.widthTracksTextView = true; c.lineFragmentPadding = 0; l.addTextContainer(c); store.addLayoutManager(l)
        let v = Words(frame: NSRect(x: 0, y: 0, width: 200, height: 46), textContainer: c)
        v.isRichText = false; v.importsGraphics = false; v.allowsUndo = true; v.drawsBackground = false; v.font = Self.font; v.textColor = NSColor(Look.ink); v.insertionPointColor = NSColor(Look.calm)
        v.textContainerInset = NSSize(width: 0, height: Self.edge); v.isVerticallyResizable = true; v.isHorizontallyResizable = false; v.autoresizingMask = [.width]; v.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        v.delegate = context.coordinator; v.string = text; v.setAccessibilityLabel("Type to Freebird")
        let s = NSScrollView(); s.documentView = v; s.drawsBackground = false; s.hasVerticalScroller = true; s.autohidesScrollers = true; s.scrollerStyle = .overlay; s.verticalScrollElasticity = .none
        return s
    }
    func updateNSView(_ s: NSScrollView, context: Context) {
        guard let v = s.documentView as? Words else { return }
        let k = context.coordinator, before = k.it; k.it = self
        s.hasVerticalScroller = Self.tooLong(text, width: s.contentSize.width); v.box = self; v.setAccessibilityPlaceholderValue(hint)
        if v.string != text {
            // Their words moved in front of what they're typing, or were put right. The cursor stays where they are.
            let fromEnd = max(0, (v.string as NSString).length - NSMaxRange(v.selectedRange())), n = (text as NSString).length
            v.string = text; v.undoManager?.removeAllActions(withTarget: v); v.setSelectedRange(NSRange(location: max(0, n - min(n, fromEnd)), length: 0))
        }
        if !k.started || before.wants != wants || before.ask != ask {
            k.started = true; v.focusSoon = wants
            // After this pass, because taking the keyboard changes the card again.
            DispatchQueue.main.async { [weak v] in
                guard let v, let w = v.window else { return }
                if k.it.wants { if w.firstResponder !== v { w.makeFirstResponder(v) }; v.focusSoon = false } else if w.firstResponder === v { w.makeFirstResponder(nil) }
            }
        }
    }
    @MainActor final class Keeper: NSObject, NSTextViewDelegate {
        var it: TypeBox, started = false
        init(_ i: TypeBox) { it = i }
        func textDidChange(_ n: Notification) { if let v = n.object as? NSTextView { it.text = v.string } }
        func textView(_ v: NSTextView, doCommandBy c: Selector) -> Bool {
            switch c {
            case #selector(NSResponder.insertNewline(_:)):
                if (v as? Words)?.shift == true { v.insertNewlineIgnoringFieldEditor(nil) } else { it.onSend() }
                return true
            case #selector(NSResponder.cancelOperation(_:)): it.onEscape(); return true
            case #selector(NSResponder.insertTab(_:)): v.window?.selectNextKeyView(nil); return true
            default: return false
            }
        }
    }
    final class Words: NSTextView {
        var box: TypeBox?, focusSoon = false, shift = false
        override func keyDown(with e: NSEvent) { shift = e.modifierFlags.contains(.shift); super.keyDown(with: e) }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if focusSoon, let window { focusSoon = false; window.makeFirstResponder(self) } }
        override func mouseDown(with e: NSEvent) { if box?.wants == false { box?.onClick() }; super.mouseDown(with: e) }
        override func paste(_ s: Any?) { if box?.hasPicture() == true { box?.addPicture() } else if box?.pasteWords() == true {} else { pasteAsPlainText(s) } }
        // Without this, Paste is grayed out in the right-click menu when a picture is all there is.
        override func validateUserInterfaceItem(_ i: any NSValidatedUserInterfaceItem) -> Bool { i.action == #selector(paste(_:)) && box?.hasPicture() == true || super.validateUserInterfaceItem(i) }
        override func validateMenuItem(_ i: NSMenuItem) -> Bool { i.action == #selector(paste(_:)) && box?.hasPicture() == true || super.validateMenuItem(i) }
        // The card itself takes anything dropped on it.
        override func updateDragTypeRegistration() { unregisterDraggedTypes() }
    }
}
