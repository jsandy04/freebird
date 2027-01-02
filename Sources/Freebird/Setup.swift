import AppKit
import SwiftUI
import FreebirdCore

/// Talk or type. The same choice in Setup and in Settings.
struct WayPicker: View {
    @ObservedObject var desk: Desk
    var body: some View {
        HStack(spacing: 14) {
            way("I'll talk", "Hold these keys, say it, let go.", "mic.fill", !desk.mostlyTypes) { desk.mostlyTypes = false }
            way("I'll type", "Tap these keys, then type.", "keyboard", desk.mostlyTypes) { desk.mostlyTypes = true }
        }
    }
    private func way(_ t: String, _ s: String, _ icon: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: icon).font(.system(size: 19)).foregroundStyle(on ? Look.calm : Look.soft).frame(width: 26)
                    Text(t).font(.round(20)).foregroundStyle(Look.ink); Spacer(minLength: 0)
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 21)).foregroundStyle(on ? Look.calm : Look.edge)
                }
                Text(s).font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .topLeading)
            .background(on ? Look.calm.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Look.calm : Look.edge, lineWidth: on ? 2.5 : 1.5)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Which voice, picked by hearing it. The same in Setup and in Settings.
struct VoicePicker: View {
    @ObservedObject var desk: Desk
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(ChatVoice.voices, id: \.self) { v in chip(v.capitalized, desk.talksBack && desk.voice == v, desk.trying == v) { desk.tryVoice(v) } }
                chip("The Mac's voice", desk.talksBack && desk.voice == "mac", desk.trying == "mac") { desk.tryVoice("mac") }
                chip("No voice", !desk.talksBack, false, quiet: true) { desk.wordsOnly() }
            }
            if desk.voiceTrouble { Text("That one couldn't connect just now. Click it again, or use the Mac's voice.").font(.system(size: 15, weight: .medium)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true) }
            if !Speaker.hasNaturalVoice, desk.brain.signedIn, !desk.brain.memory.isNew {
                Button { desk.betterMacVoice() } label: { Label("Make the Mac's voice sound better", systemImage: "arrow.down.circle").font(.round(16, .medium)) }.buttonStyle(.plain).foregroundStyle(Look.calm)
                Text("A Siri voice is free, works without the internet, and never uses your ChatGPT plan. I'll take you there.").font(.system(size: 15)).lineSpacing(2).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }
            Text("The first one takes a couple of seconds. They use a little of your ChatGPT plan while they talk, except the Mac's voice. My words are always on the screen too.").font(.system(size: 15)).lineSpacing(2).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { desk.speaker.readyMac() }
    }
    private func chip(_ t: String, _ on: Bool, _ playing: Bool, quiet: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 8) {
                Image(systemName: quiet ? "speaker.slash.fill" : playing ? "speaker.wave.3.fill" : on ? "checkmark" : "play.fill").font(.system(size: 13, weight: .semibold)).symbolEffect(.variableColor.iterative, isActive: playing && !still)
                Text(t).font(.round(16, .medium)).fixedSize()
            }
            .foregroundStyle(on ? Look.onAccent : Look.ink).frame(maxWidth: .infinity).frame(height: 46)
            .background(on ? Look.calm : Look.line.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The bird on a wire, in the same sky as its picture in the Dock. It hops along as each step is done, so they can see how much is left.
struct Wire: View {
    let count: Int, at: Int
    @Environment(\.accessibilityReduceMotion) private var still
    private static let high = Look.c(0x8ED0E2, 0x24525E), low = Look.c(0x3E94A5, 0x17363F)
    var body: some View {
        GeometryReader { g in
            let from: CGFloat = 60, gap = (g.size.width - from * 2) / CGFloat(max(1, count - 1)), y: CGFloat = 112
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Self.high, Self.low], startPoint: .top, endPoint: .bottom)
                ForEach([(0.10, 0.20, 92.0), (0.46, 0.12, 120), (0.78, 0.30, 84)], id: \.0) { x, h, w in Capsule().fill(.white.opacity(0.3)).frame(width: w, height: 20).offset(x: g.size.width * x, y: g.size.height * h) }
                Rectangle().fill(.white.opacity(0.55)).frame(height: 3).offset(y: y)
                Rectangle().fill(.white).frame(width: from + gap * CGFloat(at), height: 3).offset(y: y)
                ForEach(0..<count, id: \.self) { i in Circle().fill(i <= at ? .white : Self.low).overlay(Circle().strokeBorder(.white, lineWidth: 2.5)).frame(width: 13, height: 13).offset(x: from + gap * CGFloat(i) - 6.5, y: y - 5) }
                BirdView().frame(width: 74, height: 58).scaleEffect(x: -1).offset(x: from + gap * CGFloat(at) - 38, y: y - 57)
            }.animation(still ? nil : .spring(duration: 0.55, bounce: 0.35), value: at)
        }.frame(height: 146).clipped().accessibilityElement(children: .ignore).accessibilityLabel("Step \(at + 1) of \(count)")
    }
}

/// The first few minutes. One thing at a time, and it moves on by itself when that thing is done.
struct SetupView: View {
    enum Page: Int, CaseIterable { case hello, app, signIn, hands, ears, pictures, ready, way, voice }
    @ObservedObject var desk: Desk
    var done: () -> Void
    var again = false, preview: Page?
    @State private var page = Page.hello
    @State private var mic = Listener.microphoneAllowed
    @State private var eyes = CGPreflightScreenCaptureAccess()
    @State private var hands = Hands.allowed
    @State private var speech = false
    @State private var skipped = false
    @State private var opened = false
    @State private var problem: String?
    @Environment(\.accessibilityReduceMotion) private var still

    private var hasApp: Bool { CodexClient.locate() != nil }
    private func ok(_ p: Page) -> Bool {
        switch p {
        case .app: return hasApp
        case .signIn: return desk.brain.signedIn
        case .hands: return hands
        case .ears: return mic || !Listener.hasMicrophone
        case .pictures: return eyes || skipped
        default: return false
        }
    }
    private var shown: Page { preview ?? page }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Wire(count: Page.allCases.count, at: shown.rawValue)
            VStack(alignment: .leading, spacing: 18) {
                Group { step(shown) }.id(shown).transition(.opacity)
                Spacer(minLength: 0)
                if let problem { Text(problem).font(.system(size: 16)).foregroundStyle(Look.listen).fixedSize(horizontal: false, vertical: true) }
            }.padding(.horizontal, 36).padding(.top, 28).padding(.bottom, 24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 620, height: 620, alignment: .topLeading).background(Look.paper)
        .animation(still ? nil : .easeInOut(duration: 0.25), value: shown)
        .task {
            guard preview == nil else { return }
            if again { page = .app }
            Task { do { try await Listener.prepare(); speech = true } catch { problem = "I couldn't get ready to listen yet. You can type to me, and I'll try again later." } }
            var n = 0
            while !Task.isCancelled {
                // What the Mac allows is quick to look at. The ChatGPT side is asked less often.
                if n % 3 == 0 { try? await desk.brain.connect(); await desk.brain.refreshAccount(); Status.save(desk.brain, speech: speech) }
                n += 1; mic = Listener.microphoneAllowed; hands = Hands.allowed; eyes = CGPreflightScreenCaptureAccess(); moveOn()
                try? await Task.sleep(for: .seconds(1.3))
            }
        }
    }
    /// Skips whatever is already done, and never goes back by itself.
    private func moveOn() { while page != .hello, page.rawValue < Page.ready.rawValue, ok(page) { problem = nil; opened = false; page = Page(rawValue: page.rawValue + 1) ?? .ready } }
    private func go(_ p: Page) { page = p }

    @ViewBuilder private func step(_ p: Page) -> some View {
        switch p {
        case .hello: ask("Hi, I'm Freebird!", "I use your Mac for you while you watch. Just tell me what you want, in your own words.\n\nFirst I need a few okays from you and your Mac. You only do this once, and there's no hurry.", "Let's go") { page = .app; moveOn() }
        case .app: ask("First, the ChatGPT app", "It does my thinking, on the plan you already have.\n\nPut it in Applications, open it once, then come back here.", "Get the ChatGPT app") { NSWorkspace.shared.open(URL(string: "https://chatgpt.com/download")!) }
        case .signIn: ask("Sign in to ChatGPT", "Your browser opens. Sign in the way you always do, then come back here. I'll notice.", "Sign in") {
            Task { do { if let u = try await desk.brain.signInPage() { NSWorkspace.shared.open(u) } } catch { problem = error.localizedDescription } }
        }
        case .hands: let list = Hands.permissionList(), old = list != Hands.newestList
            ask("Let me use your apps", old ? "Your Mac opens a list called \(list). Find me in it and turn me on, so it looks like this:"
                : "Your Mac opens a page called \(list). Click the + under the list and pick Freebird. Then choose Override System Protections, so I can help in any app you ask me to.\n\nYour Mac double-checks a few times and asks for its password. You can turn me off there whenever you like.", old ? "Open the list" : "Open the page", picture: old) { opened = true; Hands.askForPermission() }
        case .ears: ask("Let me hear you", "Your Mac will ask if that's okay. Click Allow. I listen when you turn me on to talk, and for a few seconds when I ask you something back. Your words go to ChatGPT, and so does the recording, so I hear you right. You can turn that off in Settings.", Listener.microphoneRefused && preview == nil ? "Open the list" : "Turn on my ears", later: "I'll just type") {
            if Listener.microphoneRefused { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!) } else { Task { mic = await Listener.askForMicrophone(); moveOn() } }
        } skip: { desk.mostlyTypes = true; go(.pictures) }
        case .pictures: ask("Let me see pictures too", "Some screens have no words I can read: maps, charts, little buttons with only a picture on them. This is how I see those. Your Mac calls it Screen Recording. I only take pictures of the window I'm working in, while I'm doing something for you.", "Allow it", later: "Skip this") { CGRequestScreenCaptureAccess() } skip: { skipped = true; moveOn() }
        case .ready:
            VStack(alignment: .leading, spacing: 20) {
                title("That was the hard part!", "You won't have to do any of this again. From now on:")
                VStack(alignment: .leading, spacing: 14) {
                    fact("sun.max.fill", "I open when your Mac starts. It can sleep like always: touch a key and I'm here.")
                    fact("arrow.down.circle.fill", "I keep myself up to date.")
                    fact("bird.fill", "The bird at the top of your screen shows me or puts me away.")
                    fact("hand.raised.fill", "I always ask before I send, buy or delete anything.")
                }
                Big("Next", wide: false) { go(.way) }.padding(.top, 6)
            }
        case .way:
            VStack(alignment: .leading, spacing: 22) {
                title("How will you mostly use me?", "You can always do either one.")
                WayPicker(desk: desk)
                VStack(alignment: .leading, spacing: 12) {
                    Text(desk.mostlyTypes ? "Tap these together, then type" : "Hold these down together while you talk").font(.round(17)).foregroundStyle(Look.ink)
                    Keycaps(choice: desk.keyChoice)
                }
                Big("Next", wide: false) { go(.voice) }.padding(.top, 2)
            }
        case .voice:
            VStack(alignment: .leading, spacing: 20) {
                title("How should I sound?", "Click one to hear it.")
                VoicePicker(desk: desk)
                Big(desk.brain.memory.isNew ? "Say hello" : "Done", wide: false) { desk.speaker.stop(); done(); if desk.brain.memory.isNew { desk.brain.getToKnowHer() } }
            }
        }
    }
    private func title(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t).font(.round(30, .bold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
            Text(s).font(.system(size: 18)).lineSpacing(4).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func fact(_ icon: String, _ s: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Group { if icon == "bird.fill" { BirdView().frame(width: 26, height: 20) } else { Image(systemName: icon).font(.system(size: 18)).foregroundStyle(Look.calm) } }.frame(width: 28)
            Text(s).font(.system(size: 17)).lineSpacing(2).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func ask(_ t: String, _ s: String, _ button: String, later: String? = nil, picture: Bool = false, _ go: @escaping () -> Void, skip: @escaping () -> Void = {}) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            title(t, s)
            if picture { switchPicture }
            HStack(spacing: 20) {
                Big(button, wide: false, go)
                if let later { Button(action: skip) { Text(later).font(.round(17)).foregroundStyle(Look.calm).frame(height: 48).contentShape(Rectangle()) }.buttonStyle(.plain) }
            }
            if opened || preview == .hands, picture { Text("Waiting for you to turn me on. Take your time, I'll notice.").font(.system(size: 16)).foregroundStyle(Look.soft) }
        }
    }
    /// What they are about to look for, drawn the way the Mac shows it.
    private var switchPicture: some View {
        HStack(spacing: 13) {
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(red: 0.30, green: 0.64, blue: 0.72)).frame(width: 40, height: 40).overlay { BirdView().frame(width: 31, height: 24) }
            Text("Freebird").font(.system(size: 17)).foregroundStyle(Look.ink)
            Spacer()
            Capsule().fill(Look.calm).frame(width: 46, height: 26).overlay(alignment: .trailing) { Circle().fill(.white).padding(3) }
        }
        .padding(.horizontal, 16).padding(.vertical, 12).background(Look.line.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).frame(width: 380)
        .accessibilityElement(children: .ignore).accessibilityLabel("A picture of the list, with Freebird turned on")
    }
}
