import AppKit
import CryptoKit
import SQLite3

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct Patcher {
    // The jump offset belongs to one exact Iggy build. Check the whole file,
    // including the local signature on the patched version.
    static let stock = "868903e4d8ee6b65e6a3dd71b857153bb253430316a1cba02605e814e6913bdb"
    static let patched = "a5f7cf262950b7516ca8ba5892fe726d7046035badbef285bdee88416f61e1dc"
    static let relative = "steamapps/common/Divinity Original Sin Enhanced Edition/Divinity - Original Sin.app"
    static let support = URL.applicationSupportDirectory.appending(path: "DOS Mouse Fix")
    let game: URL
    let storage: URL
    var library: URL { game.appending(path: "Contents/Frameworks/iggy_mac64.dylib") }
    var backup: URL { storage.appending(path: library.lastPathComponent) }
    var version: String {
        let url = game.appending(path: "Contents/Info.plist")
        return NSDictionary(contentsOf: url)?["CFBundleVersion"] as? String ?? "Unknown"
    }

    // Galaxy is optional. If its database is unavailable, discovery continues
    // with registered apps and the Applications folders.
    static func galaxyPaths(_ file: URL) -> [URL] {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(file.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return [] }
        var query: OpaquePointer?
        let sql = "SELECT installationPath FROM InstalledBaseProducts"
        guard sqlite3_prepare_v2(db, sql, -1, &query, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(query) }
        var paths = [URL]()
        while sqlite3_step(query) == SQLITE_ROW {
            guard let value = sqlite3_column_text(query, 0) else { continue }
            let path = String(cString: value)
            if path.hasPrefix("/") { paths.append(URL(fileURLWithPath: path)) }
        }
        return paths
    }

    static func locate(
        steam: URL = URL.applicationSupportDirectory.appending(path: "Steam"),
        galaxy: URL = URL(fileURLWithPath: "/Users/Shared/GOG.com/Galaxy/Storage/galaxy-2.0.db"),
        registered: [URL] = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: "com.larian.dosee"),
        applications: [URL] = FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
    ) -> [URL] {
        // Steam lists additional library roots in the path fields of this file.
        let file = steam.appending(path: "steamapps/libraryfolders.vdf")
        let vdf = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        var roots = [steam]
        for line in vdf.split(separator: "\n") {
            let fields = line.split(separator: "\"", omittingEmptySubsequences: false)
            if fields.count >= 4, fields[1] == "path", fields[3].hasPrefix("/") {
                roots.append(URL(fileURLWithPath: String(fields[3])))
            }
        }
        let fm = FileManager.default
        func children(_ url: URL) -> [URL] {
            (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        }
        var candidates = roots.map { $0.appending(path: relative) }
        for folder in galaxyPaths(galaxy) {
            candidates += folder.pathExtension == "app" ? [folder] : children(folder)
        }
        candidates += registered
        for root in applications.flatMap({ [$0, $0.appending(path: "GOG Galaxy/Games"), $0.appending(path: "GOG Games")] }) {
            for item in children(root) where item.lastPathComponent.localizedCaseInsensitiveContains("Divinity") {
                candidates += item.pathExtension == "app" ? [item] : children(item)
            }
        }
        // The same game can appear through several sources. Preserve discovery
        // order so Steam stays first when more than one copy is installed.
        var seen = Set<String>()
        return candidates.filter { url in
            guard url.pathExtension == "app",
                  fm.fileExists(atPath: url.appending(path: "Contents/Frameworks/iggy_mac64.dylib").path)
            else { return false }
            let name = url.lastPathComponent.lowercased().filter { $0.isLetter || $0.isNumber }
            guard name == "divinityoriginalsinapp" || name == "divinityoriginalsinenhancededitionapp"
                    || Bundle(url: url)?.bundleIdentifier == "com.larian.dosee" else { return false }
            return seen.insert(url.resolvingSymlinksInPath().standardizedFileURL.path).inserted
        }
    }

    static func digest(_ url: URL) throws -> String {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw Failure("The game library must be a regular file.")
        }
        return try SHA256.hash(data: Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }

    func installed() throws -> Bool {
        guard version == "2.0.119.430" else {
            throw Failure("Select the Mac release of Divinity Original Sin Enhanced Edition, build 2.0.119.430.")
        }
        switch try Self.digest(library) {
        case Self.stock: return false
        case Self.patched: return true
        default: throw Failure("Unrecognized Iggy library. The game files will stay unchanged.")
        }
    }

    func checkBackup() throws {
        guard (try? Self.digest(backup)) == Self.stock else {
            throw Failure("Original backup missing or invalid. Repair the game through Steam or GOG, or reinstall from the original installer.")
        }
    }

    private func codesign(_ arguments: [String], _ file: URL) throws {
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        tool.arguments = arguments + [file.path]
        try tool.run()
        tool.waitUntilExit()
        guard tool.terminationStatus == 0 else {
            throw Failure("macOS could not sign or verify the library. The game is unchanged.")
        }
    }

    var running: Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.larian.dosee" || $0.bundleURL?.standardizedFileURL.path == game.standardizedFileURL.path
        }
    }

    func apply(restore: Bool) throws {
        let fm = FileManager.default
        guard try installed() == restore else { throw Failure("Game files changed. Refresh the status.") }
        // Never overwrite an existing backup. Both actions start from the
        // verified original, so restoring needs no reverse patch.
        if !restore && !fm.fileExists(atPath: backup.path) {
            try fm.createDirectory(at: storage, withIntermediateDirectories: true)
            try fm.copyItem(at: library, to: backup)
        }
        try checkBackup()
        // Stage beside the installed file so the final rename is atomic.
        let folder = library.deletingLastPathComponent().appending(path: UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }
        let candidate = folder.appending(path: library.lastPathComponent)
        try fm.copyItem(at: backup, to: candidate)
        guard try Self.digest(candidate) == Self.stock else { throw Failure("Backup copy failed verification.") }
        if !restore {
            // At 0x261f0 Iggy skips hit testing when the mouse stays on the same
            // pixel. The game reads the empty result as a miss. Jump to the
            // normal hit test instead. x86 computes the target from the next
            // instruction, so the displacement is 0x2620b - 0x261f5 = 0x16.
            let handle = try FileHandle(forWritingTo: candidate)
            try handle.seek(toOffset: 0x261f0)
            try handle.write(contentsOf: Data([0xe9, 0x16, 0, 0, 0]))
            try handle.close()
            // Editing the jump invalidates the library signature. Sign only
            // the staged copy with a local ad-hoc signature.
            try codesign(["-fs", "-"], candidate)
        }
        try codesign(["--verify", "--strict"], candidate)
        guard try Self.digest(candidate) == (restore ? Self.stock : Self.patched),
              try installed() == restore else { throw Failure("Library verification failed. The game is unchanged.") }
        guard !running else {
            throw Failure("Quit Divinity before changing the game files.")
        }
        guard rename(candidate.path, library.path) == 0 else {
            throw Failure("Could not replace the library. Check write access to the game folder.")
        }
    }
}
