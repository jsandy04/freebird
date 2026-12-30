import AppKit
import Darwin

/// A look at how the Mac is doing, for "why is my computer so slow?" It only reads. Nothing is changed.
public enum Checkup {
    private static func run(_ path: String, _ a: [String]) -> String {
        let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: path); p.arguments = a; p.standardOutput = o; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return "" }
        let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return String(decoding: d, as: UTF8.self)
    }
    private static func size(_ b: Double) -> String { b >= 1e9 ? String(format: "%.1f GB", b / 1e9) : String(format: "%.0f MB", b / 1e6) }

    public static func report() -> String {
        // The second sample is the real one: the first counts since each program started.
        let raw = run("/usr/bin/top", ["-l", "2", "-s", "1", "-n", "400", "-stats", "pid,cpu,mem"]).components(separatedBy: "Processes:").last ?? ""
        var cpu: [pid_t: Double] = [:], mem: [pid_t: Double] = [:]
        for l in raw.split(separator: "\n") {
            let c = l.split(separator: " ", omittingEmptySubsequences: true); guard c.count >= 3, let pid = pid_t(c[0]), let u = Double(c[1]) else { continue }
            let m = c[2].trimmingCharacters(in: CharacterSet(charactersIn: "+-")), n = Double(m.dropLast()) ?? 0
            cpu[pid] = u; mem[pid] = n * (m.hasSuffix("G") ? 1e9 : m.hasSuffix("M") ? 1e6 : 1e3)
        }
        // Add helper programs to the app they belong to, so a browser's hundred tabs count as one browser.
        var apps: [String: (cpu: Double, mem: Double, parts: Int, open: Bool)] = [:]
        let running = Dictionary(NSWorkspace.shared.runningApplications.map { ($0.processIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        for l in run("/bin/ps", ["-axo", "pid=,comm="]).split(separator: "\n") {
            let t = l.trimmingCharacters(in: .whitespaces), i = t.firstIndex(of: " ") ?? t.endIndex; guard let pid = pid_t(t[..<i]) else { continue }
            let path = String(t[i...]).trimmingCharacters(in: .whitespaces)
            var name = path.range(of: ".app/").map { ((String(path[..<$0.lowerBound]) as NSString).lastPathComponent) } ?? (path as NSString).lastPathComponent
            if path.contains("com.apple.WebKit") { name = "Web pages (mostly Safari tabs)" }
            let front = running[pid].map { $0.activationPolicy == .regular } ?? false
            var a = apps[name] ?? (0, 0, 0, false)
            a.cpu += cpu[pid] ?? 0; a.mem += mem[pid] ?? 0; a.parts += 1; a.open = a.open || front || path.contains("com.apple.WebKit"); apps[name] = a
        }
        func line(_ k: String) -> String { let a = apps[k]!; return "- \(k): \(size(a.mem)) of memory, \(Int(a.cpu))% of one processor core\(a.open ? "" : " (runs in the background)")" }
        let hungry = apps.keys.sorted { apps[$0]!.mem > apps[$1]!.mem }.prefix(8), busy = apps.keys.filter { apps[$0]!.cpu >= 8 }.sorted { apps[$0]!.cpu > apps[$1]!.cpu }.prefix(6)

        var out = "", swap = xsw_usage(), n = MemoryLayout<xsw_usage>.size, level: Int32 = 0, k = MemoryLayout<Int32>.size
        sysctlbyname("vm.swapusage", &swap, &n, nil, 0); sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &k, nil, 0)
        let i = ProcessInfo.processInfo
        out += "This Mac has \(Int((Double(i.physicalMemory) / 1_073_741_824).rounded())) GB of memory. Pressure is \(level >= 4 ? "critical: it is short of memory" : level >= 2 ? "high: it is getting short of memory" : "normal"). It has moved \(size(Double(swap.xsu_used))) of memory out to disk, which is slow when it is several GB.\n"
        if let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]), let free = v.volumeAvailableCapacityForImportantUsage, let all = v.volumeTotalCapacity {
            out += "Disk: \(size(Double(free))) free of \(size(Double(all))).\(Double(free) < 15e9 ? " That is low enough to slow it down." : "")\n"
        }
        out += "On for \(Int(i.systemUptime / 86400)) days since the last restart. "
        out += "Heat: \([0: "normal", 1: "warm", 2: "hot, so it is slowing itself down", 3: "very hot, so it is slowing itself down a lot"][i.thermalState.rawValue] ?? "normal"). Low power mode is \(i.isLowPowerModeEnabled ? "on, which makes it slower" : "off").\n"
        let batt = run("/usr/bin/pmset", ["-g", "batt"]); if let r = batt.range(of: #"\d+%; [a-z ]+"#, options: .regularExpression) { out += "Battery: \(batt[r])\n" }
        out += "\nUsing the most memory:\n" + hungry.map(line).joined(separator: "\n")
        out += "\n\nWorking the hardest right now:\n" + (busy.isEmpty ? "- Nothing much" : busy.map(line).joined(separator: "\n"))
        return out
    }

    /// Asks apps to quit the normal way, so they can offer to save. Never forces them.
    @MainActor public static func quit(_ names: [String]) async -> String {
        var asked: [(String, NSRunningApplication)] = [], out: [String] = []
        for n in names {
            guard let r = NSWorkspace.shared.runningApplications.first(where: { $0.activationPolicy == .regular && $0.localizedName?.caseInsensitiveCompare(n) == .orderedSame }) else { out.append("\(n) isn't open."); continue }
            if r.processIdentifier == ProcessInfo.processInfo.processIdentifier || ["com.apple.finder", "com.openai.chat", "com.openai.codex"].contains(r.bundleIdentifier ?? "") { out.append("\(n) has to stay open."); continue }
            r.terminate(); asked.append((n, r))
        }
        for _ in 0..<30 { if asked.allSatisfy({ $0.1.isTerminated }) { break }; try? await Task.sleep(for: .milliseconds(200)) }
        for (n, r) in asked { out.append(r.isTerminated ? "\(n) closed." : "\(n) is still open. It may be asking about unsaved work.") }
        return out.joined(separator: " ")
    }
}
