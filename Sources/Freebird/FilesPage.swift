import AppKit
import FreebirdCore
import SwiftUI

/// Everything it made, saved or put away, newest first, each with a button that shows it.
struct FilesPage: View {
    @ObservedObject var desk: Desk
    @ObservedObject var filing: Filing
    private var home: URL { desk.brain.studio.out }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Where things are").font(.round(28, .bold)).foregroundStyle(Look.ink)
            Text("Everything I made or put away for you, newest first. Each project has its own folder.").font(.system(size: 17)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
        }
        if FileManager.default.fileExists(atPath: home.path) { Big("Open the folder with what I made", .outline, wide: false) { NSWorkspace.shared.open(home) }.fixedSize() }
        if filing.all.isEmpty { Text("Nothing yet. When I make or move something, it shows up here.").font(.system(size: 17)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true) }
        VStack(alignment: .leading, spacing: 0) { ForEach(filing.all.prefix(40)) { row($0) } }
        Text("You can also just ask: “where is this file?” or “where did you put it?”").font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
    }
    private func row(_ i: Filing.Item) -> some View {
        let u = filing.place(i)
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: i.kind == .made ? "wand.and.stars" : i.kind == .saved ? "photo.fill" : "folder.fill").font(.system(size: 17)).foregroundStyle(Look.calm).frame(width: 40, height: 40).background(Look.calm.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(i.kind == .moved ? "Put away \(i.what)" : i.what).font(.round(17)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                Text(u.map { "In " + Filing.trail($0) } ?? "Not there anymore. You may have put it in the Trash.").font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                Text(Routines.moment(i.when).prefix(1).uppercased() + Routines.moment(i.when).dropFirst()).font(.system(size: 13)).foregroundStyle(Look.soft)
            }.accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if let u { Big("Show me", .outline, wide: false) { Filing.reveal(u) }.fixedSize().accessibilityLabel("Show me \(i.what)") }
            else { Button("Forget it") { filing.forget(i) }.buttonStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(Look.soft).padding(.top, 10) }
        }.padding(.vertical, 10)
    }
}
