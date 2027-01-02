import AppKit
import SwiftUI
import FreebirdCore

/// Something that comes to them: a reminder, a morning brief, or what it found on the side.
struct Arrival: Identifiable, Equatable {
    let id = UUID()
    let title: String, text: String, reminder: Bool, routine: Routine?
}

extension Desk {
    func watchTheClock() {
        brain.onReminder = { [weak self] r in self?.arrive(Arrival(title: r.title, text: r.what, reminder: true, routine: r)) }
        brain.errands.onDone = { [weak self] title, text, id, ok in
            guard let self else { return }
            if let id { self.brain.routines.finished(id, said: text, trouble: ok ? "" : text) }
            if !text.isEmpty { self.arrive(Arrival(title: title, text: text, reminder: false, routine: id.flatMap { i in self.brain.routines.all.first { $0.id == i } })) }
        }
        brain.startClock()
    }
    private func arrive(_ a: Arrival) {
        incoming.append(a)
        // The screen may have gone dark while it waited. If the Mac is locked, they get the sound now and the words once it's open, since anyone could be looking.
        if a.reminder { Awake.lightUp(); if Awake.isLocked { NSSound(named: "Glass")?.play() } }
        guard handing == nil else { return }
        handing = Task { [weak self] in
            while let s = self, !s.incoming.isEmpty { if s.goodMoment(for: s.incoming[0]) { s.show(s.incoming.removeFirst()) }; try? await Task.sleep(for: .seconds(1)) }
            self?.handing = nil
        }
    }
    /// A reminder is for a certain time, so it only waits for them to finish a sentence. Anything else waits until they are at the Mac
    /// and have stopped typing for a moment, so it never lands in the middle of a thought or in an empty room.
    private func goodMoment(for a: Arrival) -> Bool {
        guard arrived == nil, !listening, !typing, !draftWaiting, brain.question == nil, !Awake.isLocked else { return false }
        if a.reminder { return true }
        let still = Awake.idle; return !brain.busy && !speaker.isSpeaking && brain.studio.job == nil && (!asksBack || a.routine == nil) && still > 4 && still < 120
    }
    /// It comes with a soft sound and waits. It isn't read out loud by itself, since someone else may be in the room.
    private func show(_ a: Arrival) {
        arrived = a; shown = true; NSSound(named: a.reminder ? "Glass" : "Purr")?.play()
        guard a.reminder else { return }
        // If they had stepped away, it says so once more when they are back.
        let away = Awake.idle > 120
        if away { Task { while arrived?.id == a.id, Awake.idle > 5 { try? await Task.sleep(for: .seconds(2)) }; if arrived?.id == a.id { NSSound(named: "Glass")?.play() } } }
    }
    func gotArrival() { arrived = nil; speaker.stop() }
    func later() { if let r = arrived?.routine { brain.routines.snooze(r, minutes: 10); brain.startClock() }; arrived = nil }
    func readArrival() { if let a = arrived { speaker.read(a.title + ". " + a.text) } }

    // MARK: Connecting an account

    /// Opens the one page where it gets connected, and notices by itself when it is done.
    func connect(_ k: Connections.Known) {
        connecting = k.name; suggested = nil; brain.connectingLately = Date(); brain.show(k.page); shown = true
        brain.guide(to: "Connect", say: k.steps ?? "Click Connect on that page, then pick your account. If ChatGPT asks you to sign in, use the same account as always. I'll notice when it's done.")
        brain.onGuided = { [weak self] in guard let self, self.connecting == k.name else { return }; self.note = "Checking with ChatGPT…"; self.watchFor(k, hurry: true) }
        watchFor(k, hurry: false)
    }
    /// Looks every couple of seconds at first, then less and less, for a quarter of an hour. Someone may have to find a password.
    private func watchFor(_ k: Connections.Known, hurry: Bool) {
        connectWatch?.cancel()
        connectWatch = Task { [weak self] in
            let start = Date(); if !hurry { try? await Task.sleep(for: .seconds(4)) }
            while Date().timeIntervalSince(start) < 900 {
                guard let s = self, !Task.isCancelled, s.connecting == k.name else { return }
                if await s.brain.isConnected(k) {
                    guard !Task.isCancelled else { return }
                    s.brain.log?("CONNECTED \(k.name), noticed after \(Int(Date().timeIntervalSince(start)))s"); s.connecting = nil; s.note = nil; s.brain.doneGuiding(); s.shown = true; s.brain.announce("\(k.name) is connected. " + Self.tryAsking(k.name), about: "Connect \(k.name)"); NSSound(named: "Glass")?.play(); return
                }
                let t = Date().timeIntervalSince(start)
                if hurry, t > 8, s.note == "Checking with ChatGPT…" { s.note = "ChatGPT says \(k.name) isn't connected yet. If the page still shows Connect, click it. I'll keep looking and tell you." }
                try? await Task.sleep(for: .seconds(t < 120 ? 2 : t < 300 ? 5 : 15))
            }
            self?.connecting = nil
        }
    }
    static func tryAsking(_ n: String) -> String { n.contains("Calendar") ? "Try asking: “What's on my calendar tomorrow?”" : n.contains("mail") || n.contains("Email") ? "Try asking: “Did anyone write me who needs an answer?”" : n.contains("Drive") ? "Try asking: “Find the spreadsheet with this year's closings.”" : "Just ask me the way you always do." }
    /// After doing something the slow way in a website that could be connected. At most once a week, and never again after three.
    func maybeSuggest() {
        guard brain.connections.looked, let k = brain.couldConnect, !brain.connections.has(k) else { return }
        let d = UserDefaults.standard, last = d.double(forKey: "suggestedAt"), n = d.integer(forKey: "suggestedTimes")
        guard n < 3, Date().timeIntervalSince1970 - last > 7 * 86400 else { return }
        d.set(Date().timeIntervalSince1970, forKey: "suggestedAt"); d.set(n + 1, forKey: "suggestedTimes"); suggested = k
    }
}

struct ArrivalView: View {
    let a: Arrival; @ObservedObject var desk: Desk
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            if a.reminder { Text(a.title).font(.round(24, .bold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true) }
            if !a.text.isEmpty { Page(text: a.text, size: 17, most: 330) }
            if a.reminder { HStack(spacing: 12) { Big("Got it", .filled(Look.yours, Look.night)) { desk.gotArrival() }; Big("In 10 minutes", .outline) { desk.later() } } }
            else { HStack(spacing: 12) { Big("Read it to me") { desk.readArrival() }; Big("Done", .outline) { desk.gotArrival() } } }
        }
    }
}
/// A letter or a brief: all of it, in a box that scrolls only when it is truly long.
struct Page: View {
    let text: String; var size: CGFloat = 16, most: CGFloat = 250
    @State private var tall: CGFloat = 0
    var body: some View {
        ScrollView {
            Text(text).font(.system(size: size)).lineSpacing(3).foregroundStyle(Look.ink).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(14)
                .background(GeometryReader { g in Color.clear.onAppear { tall = g.size.height }.onChange(of: g.size.height) { _, h in tall = h } })
        }
        .frame(height: min(most, max(44, tall))).scrollDisabled(tall <= most)
        .background(Look.line.opacity(0.4), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: In Settings

struct ConnectionsPage: View {
    @ObservedObject var desk: Desk
    @ObservedObject var links: Connections
    var body: some View {
let have = Connections.known.filter(links.has), rest = Connections.known.filter { !links.has($0) }, others = links.others
        VStack(alignment: .leading, spacing: 6) {
            Text("Connections").font(.round(28, .bold)).foregroundStyle(Look.ink)
            Text("Accounts I can go straight to, instead of clicking through a website. You still see what I find.").font(.system(size: 17)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
        }
        if !have.isEmpty { VStack(alignment: .leading, spacing: 0) { ForEach(have) { row($0, on: true) } } }
        if !others.isEmpty { Text("Also connected: \(others.joined(separator: ", ")).").font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
        ForEach(Connections.Known.Group.allCases, id: \.self) { g in
            let some = rest.filter { $0.group == g }
            if !some.isEmpty { VStack(alignment: .leading, spacing: 2) { Text(g.rawValue).font(.round(16)).foregroundStyle(Look.soft).padding(.top, 8); ForEach(some) { row($0, on: false) } } }
        }
        SitesPart(desk: desk, sites: desk.brain.sites, guides: desk.brain.guides)
        Text("Connect opens ChatGPT in your browser. Click Connect there, and pick your account. I never see your password, and I still ask before I send, share or delete anything. You can disconnect any time in ChatGPT.").font(.system(size: 15)).lineSpacing(2).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            .task { desk.brain.connectingLately = Date(); while !Task.isCancelled { await desk.brain.noticeAccounts(every: 2); if !desk.brain.connections.looked { await desk.brain.lookForConnections() }; try? await Task.sleep(for: .seconds(3)) } }
    }
    private func row(_ k: Connections.Known, on: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: k.icon).font(.system(size: 18)).foregroundStyle(Look.calm).frame(width: 40, height: 40).background(Look.calm.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2) { Text(k.name).font(.round(17)).foregroundStyle(Look.ink); Text(k.about).font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 8)
            if on { Label("Connected", systemImage: "checkmark.circle.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(Look.calm).fixedSize() }
            else if desk.connecting == k.name { HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Waiting for you").font(.system(size: 14)).foregroundStyle(Look.soft) }.fixedSize() }
            else { Big("Connect", .outline, wide: false) { desk.connect(k) }.fixedSize() }
        }.padding(.vertical, 9)
    }
}

/// Work websites with no connection. It learns them by looking around once.
struct SitesPart: View {
    @ObservedObject var desk: Desk
    @ObservedObject var sites: Sites
    @ObservedObject var guides: Guides
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Websites with no connection").font(.round(16)).foregroundStyle(Look.soft).padding(.top, 8)
            ForEach(sites.all) { s in
                HStack(spacing: 14) {
                    Image(systemName: "safari.fill").font(.system(size: 18)).foregroundStyle(Look.calm).frame(width: 40, height: 40).background(Look.calm.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) { Text(s.name).font(.round(17)).foregroundStyle(Look.ink); Text("I know \(s.pages.count) places in it.").font(.system(size: 14)).foregroundStyle(Look.soft) }
                    Spacer(minLength: 8)
                    Button("Forget it") { sites.forget(s) }.buttonStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(Look.soft)
                }
            }
            // Programs it has read the help pages of. Nothing about the person is in there, but they can still see it and clear it.
            let read = guides.all.reduce(into: [String]()) { if !$0.contains($1.on) { $0.append($1.on) } }
            ForEach(read, id: \.self) { on in
                HStack(spacing: 14) {
                    Image(systemName: "book.fill").font(.system(size: 17)).foregroundStyle(Look.calm).frame(width: 40, height: 40).background(Look.calm.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) { Text(on.contains(".") ? on : on.capitalized).font(.round(17)).foregroundStyle(Look.ink); Text("I read its help pages.").font(.system(size: 14)).foregroundStyle(Look.soft) }
                    Spacer(minLength: 8)
                    Button("Forget it") { guides.forget(on) }.buttonStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(Look.soft)
                }
            }
            Text("Your MLS, your contract system, your company's own site: I can learn those. Open one in your browser, sign in, and click this. I look around the menus for about a minute. I don't type, and I don't press anything that sends or changes something.").font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            Big("Learn the website I have open", .outline, wide: false) { desk.shown = true; desk.reply("Learn the website I have open in my browser, so you know your way around it.") }.fixedSize()
        }
    }
}

struct SchedulePage: View {
    @ObservedObject var desk: Desk
    @ObservedObject var list: Routines
    /// What a good brief covers, worked out once so nobody has to describe it.
    static let brief = "Their morning brief. First, what is on the calendar today, with times and where. Then emails from the last day, from real people, that need an answer or a decision: who, and what they need, five at most. Then anything they left unfinished. If the day is quiet, say so in one line."
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("On a schedule").font(.round(28, .bold)).foregroundStyle(Look.ink)
            Text("Reminders, and things I look up for you by myself. On my own I only look. I never send, buy or change anything.").font(.system(size: 17)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
        }
        let now = list.all.filter { r in if case .once = r.rule { return r.on }; return true }
        if now.isEmpty { Text("Nothing yet. Just say “remind me at three to call Tom,” or “brief me every morning.”").font(.system(size: 17)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true) }
        VStack(alignment: .leading, spacing: 0) { ForEach(now) { row($0) } }
        if !list.all.contains(where: { $0.title == "Morning brief" }) {
            Big("Brief me every weekday at 8", .outline, wide: false) { _ = list.add(title: "Morning brief", what: Self.brief, kind: .job, rule: .daily(hour: 8, minute: 0, days: [2, 3, 4, 5, 6])); desk.brain.startClock() }.fixedSize()
        }
        if !now.isEmpty { Toggle(isOn: $list.paused) { VStack(alignment: .leading, spacing: 4) { Text("Pause everything").font(.round(18)).foregroundStyle(Look.ink); Text("Nothing here happens until you turn this off again.").font(.system(size: 15)).foregroundStyle(Look.soft) }.frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(Switch()) }
        Text("I keep your Mac on for anything less than an hour away. If it was asleep, a reminder comes when it wakes, and a brief comes if it isn't too late to be useful. To have a brief ready when you sit down, pick “Whenever it's plugged in” under On this Mac. Reminders don't use your ChatGPT plan. Looking things up uses a little.").font(.system(size: 15)).lineSpacing(2).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
    }
    private func row(_ r: Routine) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: r.kind == .remind ? "bell.fill" : "sun.horizon.fill").font(.system(size: 17)).foregroundStyle(Look.calm).frame(width: 40, height: 40).background(Look.calm.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(r.title).font(.round(17)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                Text(Routines.say(r.rule) + "." + (r.on ? r.next.map { n in if case .once = r.rule { return "" }; return " Next: \(Routines.moment(n))." } ?? "" : " Off.")).font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                if !r.trouble.isEmpty { Text(r.trouble).font(.system(size: 14)).foregroundStyle(Look.listen).fixedSize(horizontal: false, vertical: true) }
                Button("Remove") { list.remove(r.id) }.buttonStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(Look.listen)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: Binding(get: { r.on }, set: { list.set(r.id, on: $0); desk.brain.startClock() })).toggleStyle(Switch()).labelsHidden().accessibilityLabel(r.title)
        }.padding(.vertical, 10)
    }
}
