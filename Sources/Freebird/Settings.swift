import AppKit
import ServiceManagement
import SwiftUI
import FreebirdCore

/// Everything that can be changed, in one window, a little at a time. The bird sits on whichever part is open.
struct SettingsView: View {
    enum Part: String, CaseIterable, Identifiable {
        case talking = "Talk or type", voice = "My voice", accounts = "Connections", schedule = "On a schedule", files = "Where things are", memory = "What I remember", mac = "On this Mac", help = "Updates and help"
        var id: String { rawValue }
        var icon: String { switch self { case .talking: return "bubble.left.fill"; case .voice: return "speaker.wave.2.fill"; case .accounts: return "link"; case .schedule: return "clock.fill"; case .files: return "folder.fill"; case .memory: return "heart.text.square.fill"; case .mac: return "macbook"; case .help: return "lifepreserver.fill" } }
    }
    /// What the window can do that isn't the desk's business.
    struct Levers {
        var version: () -> String = { "Freebird" }, updatesItself = Binding.constant(true), opensAtStart = Binding.constant(true)
        /// "Let ChatGPT hear my voice, so it gets me right". Its switch shows up on the first page once this is connected.
        var sendsVoice: Binding<Bool>?
        var check: () -> Void = {}, report: () -> Void = {}, setup: () -> Void = {}, bring: () -> Void = {}
    }
    @ObservedObject var desk: Desk
    let levers: Levers
    @State var part = Part.talking
    @State private var comfort = Comfort.size
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        HStack(spacing: 0) {
            side
            Group {
                if part == .memory { MemoryView(memory: desk.brain.memory, bring: levers.bring) }
                else { ScrollView { VStack(alignment: .leading, spacing: 24) { inside }.padding(30).frame(maxWidth: .infinity, alignment: .leading) } }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.background(Look.paper).frame(minWidth: 780, minHeight: 560)
    }
    private var side: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(Part.allCases.enumerated()), id: \.element) { i, p in
                Button { part = p } label: {
                    HStack(spacing: 11) {
                        Image(systemName: p.icon).font(.system(size: 17)).foregroundStyle(p == part ? Look.onAccent : Look.calm).frame(width: 26)
                        Text(p.rawValue).font(.round(17)).foregroundStyle(p == part ? Look.onAccent : Look.ink).fixedSize()
                        Spacer(minLength: 0)
                    }.padding(.horizontal, 12).frame(height: 48).background(p == part ? Look.calm : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(p == part ? .isSelected : [])
            }
            Spacer()
            Text(levers.version()).font(.system(size: 13)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true).padding(.leading, 12)
        }
        .overlay(alignment: .topTrailing) {
            BirdView().frame(width: 38, height: 30).offset(x: -6, y: CGFloat(Part.allCases.firstIndex(of: part) ?? 0) * 54 - 25)
                .animation(still ? nil : .spring(duration: 0.5, bounce: 0.35), value: part).allowsHitTesting(false)
        }
        .padding(.horizontal, 14).padding(.top, 40).padding(.bottom, 20).frame(width: 272).frame(maxHeight: .infinity).background(Look.line.opacity(0.4))
    }

    @ViewBuilder private var inside: some View {
        switch part {
        case .talking:
            title("Talk or type", "Both always work. This is what a quick tap of the keys does.")
            WayPicker(desk: desk)
            VStack(alignment: .leading, spacing: 12) {
                heading("The keys I answer to", "Pick different ones if these already do something else.")
                ForEach(HotKey.Choice.allCases, id: \.self) { c in
                    Button { desk.keyChoice = c } label: {
                        HStack(spacing: 14) { Image(systemName: c == desk.keyChoice ? "checkmark.circle.fill" : "circle").font(.system(size: 21)).foregroundStyle(c == desk.keyChoice ? Look.calm : Look.edge); Keycaps(choice: c, size: 0.86) }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(c.label).accessibilityAddTraits(c == desk.keyChoice ? .isSelected : [])
                }
            }
            toggle("Wait until I say “I'm done”", "I won't answer until you say it or click it, however long you pause.", $desk.waitForDone)
            toggle("Listen for my answer when we're talking", "When I ask you something, I listen for a few seconds. Never for sending, paying or deleting: those wait for a click. When this is off, the microphone is only on when you turn it on.", $desk.listensForAnswers)
            if let v = levers.sendsVoice { toggle("Let ChatGPT hear my voice, so it gets me right", "It hears a recording of what you ask, and this Mac deletes it right after. When this is off, your voice never leaves this Mac, but I'll get more names wrong.", v) }
        case .voice:
            title("My voice", "Click one to hear it.")
            VoicePicker(desk: desk)
        case .memory: EmptyView()
        case .accounts: ConnectionsPage(desk: desk, links: desk.brain.connections)
        case .schedule: SchedulePage(desk: desk, list: desk.brain.routines)
        case .files: FilesPage(desk: desk, filing: desk.brain.filing)
        case .mac:
            title("On this Mac", "What I do without being asked.")
            VStack(alignment: .leading, spacing: 0) {
                toggle("Use my apps without asking each time", "I still ask before I send, buy or delete anything.", Binding(get: { desk.brain.usesAnyApp }, set: { desk.brain.usesAnyApp = $0 }))
                rule
                VStack(alignment: .leading, spacing: 12) {
                    heading("How big should things be when I open them?", "Websites get bigger. PDFs always fit the window.")
                    Picker("", selection: $comfort) { ForEach(Comfort.Size.allCases, id: \.self) { Text($0.title).tag($0) } }.pickerStyle(.segmented).labelsHidden().controlSize(.large).frame(maxWidth: 340).onChange(of: comfort) { _, s in Comfort.size = s }
                }
                rule
                toggle("Give me an idea now and then", "One small thing you could ask for, when nothing else is going on.", $desk.offersIdeas)
                rule
                toggle("Keep this Mac on", "So I'm always ready. On battery, only for an hour after you last used it. Closing the lid still puts it to sleep.", $desk.keepsMacOn)
                rule
                toggle("Open when my Mac starts", "", levers.opensAtStart)
            }
        case .help:
            title("Updates and help", "")
            VStack(alignment: .leading, spacing: 14) {
                heading(levers.version(), "")
                Big(desk.update == nil ? "Check for a new version" : "Update now", desk.update == nil ? .outline : .filled(Look.calm, Look.onAccent), wide: false, levers.check)
                toggle("Update by itself", "I wait until you're not using me. It takes about ten seconds.", levers.updatesItself)
            }
            rule
            VStack(alignment: .leading, spacing: 12) {
                heading("Something not right?", "Tell the person who makes Freebird, in your own words. You see everything before it goes, and nothing is sent by itself.")
                Big("Tell us how it's going", .outline, wide: false, levers.report)
            }
            VStack(alignment: .leading, spacing: 12) {
                heading("Did your Mac stop letting me help?", "Setup shows what's missing, one step at a time.")
                Big("Go through setup again", .outline, wide: false, levers.setup)
            }
        }
    }
    private func title(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t).font(.round(28, .bold)).foregroundStyle(Look.ink)
            if !s.isEmpty { Text(s).font(.system(size: 17)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
        }
    }
    private func heading(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t).font(.round(18)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
            if !s.isEmpty { Text(s).font(.system(size: 15)).lineSpacing(2).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
        }
    }
    private func toggle(_ t: String, _ s: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) { heading(t, s).frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(Switch())
    }
    private var rule: some View { Look.line.frame(height: 1).padding(.vertical, 16) }
}

/// An on and off switch that also says On or Off, and keeps its color when the window isn't in front.
struct Switch: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration c: Configuration) -> some View {
        Button { c.isOn.toggle() } label: {
            HStack(spacing: 12) {
                c.label
                Text(c.isOn ? "On" : "Off").font(.round(15)).foregroundStyle(c.isOn ? Look.calm : Look.soft).frame(width: 28, alignment: .trailing)
                Capsule().fill(c.isOn ? Look.calm : Look.edge).frame(width: 52, height: 31).overlay(alignment: c.isOn ? .trailing : .leading) { Circle().fill(.white).padding(3) }.animation(still ? nil : .easeOut(duration: 0.16), value: c.isOn)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label } }
    }
}
