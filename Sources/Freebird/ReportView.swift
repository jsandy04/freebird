import SwiftUI
import FreebirdCore

/// Tells whoever makes Freebird what went wrong, in the person's own words. Nothing goes anywhere until they click Send.
struct ReportView: View {
    let memory: Memory, version: String
    var done: () -> Void, saved: (URL) -> Void
    @State private var words = ""
    @State private var history = true
    @State private var showing = false
    @State private var sending = false
    @State private var code: String?
    @State private var trouble: String?
    @FocusState private var writing: Bool
    /// For pictures of the app only.
    var pose: (words: String, code: String?)?
    init(memory: Memory, version: String, pose: (words: String, code: String?)? = nil, done: @escaping () -> Void, saved: @escaping (URL) -> Void) { self.memory = memory; self.version = version; self.pose = pose; self.done = done; self.saved = saved }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let c = code ?? pose?.code { sent(c) } else { form }
        }
        .padding(30).frame(width: 540, alignment: .leading).background(Look.paper)
        .onAppear { if let p = pose { words = p.words } else { writing = true } }
    }
    private var form: some View {
        Group {
            VStack(alignment: .leading, spacing: 6) {
                Text("Tell us how it's going").font(.system(size: 26, weight: .bold)).foregroundStyle(Look.ink)
                Text("What went wrong, or what do you wish I did? Say it however you like.").font(.system(size: 16)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }
            TextEditor(text: $words).font(.system(size: 17)).scrollContentBackground(.hidden).focused($writing).padding(12).frame(height: 130)
                .background(Look.line.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).accessibilityLabel("Your words")
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $history) { Text("Include what we said and did the last few days").font(.system(size: 16, weight: .medium)).foregroundStyle(Look.ink) }.toggleStyle(.checkbox)
                Text("This helps most with fixing things. It can have names and details from your work in it.").font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                Button(showing ? "Hide it" : "See exactly what gets sent") { showing.toggle() }.buttonStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(Look.calm)
                if showing {
                    ScrollView { Text(report).font(.system(size: 12)).foregroundStyle(Look.ink).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(12) }
                        .frame(height: 190).background(Look.line.opacity(0.3), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            if let t = trouble { Text(t).font(.system(size: 15)).foregroundStyle(Look.listen).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 14) {
                Button(action: send) {
                    HStack(spacing: 8) { if sending { ProgressView().controlSize(.small) }; Text(sending ? "Sending" : "Send it").font(.system(size: 17, weight: .semibold)) }
                        .foregroundStyle(Look.onAccent).padding(.horizontal, 28).frame(height: 46).background(Look.calm.opacity(ready ? 1 : 0.45), in: RoundedRectangle(cornerRadius: 13, style: .continuous)).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(!ready)
                Button("Save it to my Desktop instead") { if let u = try? Report.save(memory, version: version, words: words, history: history) { saved(u); done() } else { trouble = "I couldn't save it to your Desktop." } }
                    .buttonStyle(.plain).font(.system(size: 15, weight: .medium)).foregroundStyle(Look.calm)
            }
            Text("It goes to the person who makes Freebird. It's locked before it leaves this Mac, and only they can open it.").font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func sent(_ c: String) -> some View {
        Group {
            HStack(spacing: 12) { Image(systemName: "checkmark.circle.fill").font(.system(size: 30)).foregroundStyle(Look.calm); Text("Sent. Thank you!").font(.system(size: 26, weight: .bold)).foregroundStyle(Look.ink) }
            Text("If someone is helping you, tell them this code:").font(.system(size: 16)).foregroundStyle(Look.soft)
            Text(c.map(String.init).joined(separator: " ")).font(.system(size: 34, weight: .bold, design: .monospaced)).foregroundStyle(Look.ink).textSelection(.enabled).accessibilityLabel(c)
            Button(action: done) { Text("Done").font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.onAccent).padding(.horizontal, 28).frame(height: 46).background(Look.calm, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
        }
    }
    private var report: String { Report.text(memory, version: version, words: words, history: history) }
    private var ready: Bool { !sending && (history || !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
    private func send() {
        sending = true; trouble = nil; let r = report
        Task { do { code = try await Courier.send(r); Report.note("report sent, code \(code ?? "")") } catch { trouble = (error as? DeskError)?.errorDescription ?? "I couldn't send it. Check that you're online, or save it to your Desktop." }; sending = false }
    }
}
