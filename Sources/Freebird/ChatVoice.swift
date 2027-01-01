import AppKit
import WebKit
import FreebirdCore

/// The natural ChatGPT voice, on the person's own plan. It is a live call to OpenAI that we only use to read lines aloud.
/// It never hears her: it is sent silence. The call is closed when nobody is talking, because it is charged by the minute.
@MainActor
final class ChatVoice: NSObject, NaturalVoice, WKScriptMessageHandler, WKNavigationDelegate {
    static let voices = ["marin", "vale", "juniper", "maple", "breeze", "sol", "cove", "ember", "arbor", "spruce"]
    /// Turned down only while testing.
    static var volume = 1.0
    /// Pretends the connection is slow, for testing.
    static var slow = 0.0
    private enum State { case closed, opening, ready }
    private let brain: Brain
    private var state = State.closed { didSet { if state != .ready { speaking = false; sounding = false } } }
    private var web: WKWebView?, window: NSWindow?, thread: String?, generation = 0
    private var line: (text: String, done: (Bool) -> Void)?
    private(set) var speaking = false
    private var choppy = 0
    /// Sound is really coming out right now, which is a little after the words appear.
    private(set) var sounding = false { didSet { if sounding != oldValue { onSound?(sounding) } } }
    var onSound: ((Bool) -> Void)?
    /// The connection is too poor for this voice right now.
    var onChoppy: (() -> Void)?
    private var loud = Date.distantPast         // when sound last came out
    private var hangUp: Task<Void, Never>?, watch: Task<Void, Never>?
    var voice: String { didSet { if voice != oldValue { close() } } }

    init(brain: Brain, voice: String) { self.brain = brain; self.voice = voice; super.init(); brain.onVoice = { [weak self] m, p in self?.event(m, p) } }
    var isReady: Bool { state == .ready }

    private var since = Date()
    func open() {
        hangUp?.cancel()
        guard state == .closed else { return }
        guard brain.signedIn else {         // still connecting: try again in a moment
            let g = generation
            Task { for _ in 0..<20 { try? await Task.sleep(for: .milliseconds(300)); if self.generation != g { return }; if self.brain.signedIn { self.open(); return } } }
            return
        }
        state = .opening; generation += 1; since = Date()
        let c = WKWebViewConfiguration(); c.mediaTypesRequiringUserActionForPlayback = []; c.websiteDataStore = .nonPersistent(); c.userContentController.add(Relay(self), name: "m")
        // WebRTC needs a page that belongs to a window, so it gets a tiny invisible one.
        let w = NSWindow(contentRect: .init(x: -40, y: -40, width: 8, height: 8), styleMask: .borderless, backing: .buffered, defer: false)
        w.alphaValue = 0.01; w.ignoresMouseEvents = true; w.isReleasedWhenClosed = false; w.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .stationary]
        let v = WKWebView(frame: .init(x: 0, y: 0, width: 8, height: 8), configuration: c); v.navigationDelegate = self
        w.contentView = v; w.orderFrontRegardless(); web = v; window = w
        v.loadHTMLString(Self.page, baseURL: URL(string: "https://localhost/"))
        let g = generation
        Task { try? await Task.sleep(for: .seconds(7)); if self.generation == g, self.state == .opening { self.fail() } }
    }
    func close() {
        hangUp?.cancel(); watch?.cancel(); generation += 1
        if let t = thread { let b = brain; Task { _ = try? await b.voiceCall("thread/realtime/stop", ["threadId": t]) } }
        web?.configuration.userContentController.removeScriptMessageHandler(forName: "m"); web?.loadHTMLString("", baseURL: nil); window?.orderOut(nil)
        if state != .closed { brain.log?("VOICE closed after \(Int(Date().timeIntervalSince(since)))s") }
        web = nil; window = nil; thread = nil; state = .closed; line = nil
    }
    private func fail() { let l = line; line = nil; close(); l?.done(false) }

    func say(_ text: String, done: @escaping (Bool) -> Void) {
        guard state == .ready, let t = thread else { done(false); return }
        hangUp?.cancel(); line = (text, done); speaking = true
        web?.evaluateJavaScript("a.muted=false;a.volume=\(Self.volume)")
        let g = generation
        Task { do { try await brain.voiceCall("thread/realtime/appendText", ["threadId": t, "role": "user", "text": "Read this line aloud exactly as written, and say nothing else: \(text)"]) } catch { if self.generation == g { self.fail() } } }
        // If the line never starts or never ends, give up on it and use the Mac's voice next time.
        watch?.cancel(); watch = Task { try? await Task.sleep(for: .seconds(5 + Double(text.count) / 9)); if !Task.isCancelled, self.generation == g, self.line != nil { self.fail() } }
    }
    func hush() { let had = line != nil || speaking; line = nil; if had { close() } }
    /// Ends the call soon if nothing else is said.
    func restSoon() {
        hangUp?.cancel()
        hangUp = Task {
            // It is charged by the minute, so it hangs up in any long silence, even in the middle of a job. It takes about a second to call back.
            repeat { try? await Task.sleep(for: .seconds(20)); if Task.isCancelled { return } } while self.speaking
            self.close()
        }
    }

    private func event(_ m: String, _ p: JSON) {
        guard let t = thread, p["threadId"] as? String == t else { return }
        if m == "thread/realtime/sdp", let s = p["sdp"] as? String, let d = try? JSONSerialization.data(withJSONObject: [s]) { web?.evaluateJavaScript("answer(\(String(decoding: d, as: UTF8.self))[0])") }
        else if m == "thread/realtime/error" { brain.log?("VOICE \(p["message"] ?? "")"); fail() }
        else if m == "thread/realtime/closed", state == .ready { fail() }
        else if m == "thread/realtime/transcript/done", p["role"] as? String == "assistant", let l = line {
            watch?.cancel(); line = nil; let g = generation
            // The sound runs behind the words, so wait until it has really gone quiet before anyone listens for an answer.
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                for _ in 0..<80 { if self.generation != g { return }; if Date().timeIntervalSince(self.loud) > 0.55 { break }; try? await Task.sleep(for: .milliseconds(100)) }
                guard self.generation == g else { return }; self.speaking = false; self.sounding = false; self.restSoon(); self.brain.log?("VOICE spoke: \(l.text.prefix(60))"); l.done(true) }
        }
    }
    func webView(_ v: WKWebView, didFinish n: WKNavigation!) { v.evaluateJavaScript("offer()") }
    fileprivate func heard(_ k: String, _ v: String) {
        switch k {
        case "offer":
            let g = generation
            Task {
                do {
                    if Self.slow > 0 { try? await Task.sleep(for: .seconds(Self.slow)) }
                    let t = try await brain.voiceThread(); guard self.generation == g else { return }
                    self.thread = t
                    try await brain.voiceCall("thread/realtime/start", ["threadId": t, "outputModality": "audio", "version": "v3", "voice": voice, "includeStartupContext": false, "clientManagedHandoffs": true,
                        "prompt": "You are only a reading voice for a kind, capable helper. When you are given a line, read it aloud once, word for word, warmly and naturally, like a friend sitting next to them. Never answer it, add to it or change it. Otherwise stay silent. Never delegate anything.",
                        "transport": ["type": "webrtc", "sdp": v]])
                } catch { if self.generation == g { self.fail() } }
            }
        case "open": brain.log?("VOICE ready"); state = .ready; restSoon()
        case "chop":        // how much of the last few seconds never arrived and had to be made up, which sounds garbled
            if let c = Double(v), speaking, c > 8 { choppy += 1; brain.log?("VOICE choppy \(v)%"); if choppy >= 2 { onChoppy?() } }
        case "loud": loud = Date(); if speaking { sounding = true }
        case "fail": brain.log?("VOICE \(v)"); fail()
        case "state": if ["failed", "disconnected"].contains(v), state != .closed { fail() }
        default: break
        }
    }
    func userContentController(_ u: WKUserContentController, didReceive s: WKScriptMessage) { }

    /// Breaks the reference cycle WebKit makes with its message handler.
    private final class Relay: NSObject, WKScriptMessageHandler {
        weak var to: ChatVoice?
        init(_ t: ChatVoice) { to = t }
        func userContentController(_ u: WKUserContentController, didReceive s: WKScriptMessage) {
            if let b = s.body as? [String: Any], let k = b["k"] as? String { to?.heard(k, b["v"] as? String ?? "") }
        }
    }
    private static let page = """
    <audio id=a autoplay></audio><script>
    let pc; const say=(k,v)=>webkit.messageHandlers.m.postMessage({k,v:''+v});
    async function offer(){ try{
      pc=new RTCPeerConnection(); const c=new AudioContext(), d=c.createMediaStreamDestination(), o=c.createOscillator(), g=c.createGain();
      g.gain.value=0.00002; o.connect(g); g.connect(d); o.start(); await c.resume(); d.stream.getTracks().forEach(t=>pc.addTrack(t,d.stream));
      pc.createDataChannel('oai-events').onopen=()=>say('open','');
      pc.onconnectionstatechange=()=>say('state',pc.connectionState);
      pc.ontrack=e=>{ try{ e.receiver.jitterBufferTarget=250 }catch(x){} a.srcObject=e.streams[0]||new MediaStream([e.track]); a.play().catch(x=>say('fail',x)) };
      let last=0, la=0, lb=0; setInterval(async()=>{ if(!pc||pc.connectionState!='connected') return; (await pc.getStats()).forEach(r=>{ if(r.type=='inbound-rtp'&&r.kind=='audio'){ const e=r.totalAudioEnergy||0; const all=r.totalSamplesReceived||0, bad=r.concealedSamples||0; if(all-la>48000*3){ say('chop',((bad-lb)*100/(all-la)).toFixed(1)); la=all; lb=bad } if(e-last>0.00002) say('loud',''); last=e } }) },200);
      const f=await pc.createOffer(); await pc.setLocalDescription(f);
      await new Promise(r=>{ if(pc.iceGatheringState=='complete') r(); else { pc.onicegatheringstatechange=()=>pc.iceGatheringState=='complete'&&r(); setTimeout(r,1200) } });
      say('offer',pc.localDescription.sdp) }catch(x){ say('fail',x) } }
    async function answer(s){ try{ await pc.setRemoteDescription({type:'answer',sdp:s}) }catch(x){ say('fail',x) } }
    </script>
    """
}
