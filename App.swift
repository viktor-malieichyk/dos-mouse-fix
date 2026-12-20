import SwiftUI

@MainActor final class Model: ObservableObject {
    @Published var game: URL?
    @Published var games: [URL]
    // nil means the selected copy has not passed verification. Disable both actions.
    @Published var installed: Bool?
    @Published var message: String?
    @Published var running = false
    let storage: URL
    var patch: Patcher? { game.map { Patcher(game: $0, storage: storage) } }

    init(games: [URL], storage: URL) {
        self.games = games
        self.game = games.first
        self.storage = storage
        refresh()
    }

    func report(_ error: Error) {
        message = error.localizedDescription
        let entry = "\(Date()) \(error.localizedDescription)\n"
        NSLog("%@", entry)
        try? FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        try? Data(entry.utf8).write(to: storage.appending(path: "last-error.log"), options: .atomic)
    }

    // A Steam update or repair can replace the library while this window is open.
    func refresh() {
        message = nil
        installed = nil
        running = patch?.running ?? false
        guard let patch else { return }
        do {
            installed = try patch.installed()
            if installed == true { try patch.checkBackup() }
        } catch { report(error) }
    }

    func change() {
        guard let patch, let installed else { return }
        do {
            try patch.apply(restore: installed)
            refresh()
        } catch {
            refresh()
            report(error)
        }
    }

    func select(_ url: URL) {
        game = url
        refresh()
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.title = "Choose Divinity Original Sin Enhanced Edition"
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = game?.deletingLastPathComponent()
        if panel.runModal() == .OK, let url = panel.url { select(url) }
    }
}

struct WindowContent: View {
    @ObservedObject var model: Model
    var fixed: Bool { model.installed == true }
    var status: String {
        if model.game == nil { return "Game not found" }
        if model.installed == nil { return "Cannot patch" }
        return fixed ? "Fix installed" : "Original library"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 68, height: 68)
                VStack(alignment: .leading, spacing: 5) {
                    Text("DOS Mouse Fix").font(.system(size: 25, weight: .bold))
                    Text("Divinity: Original Sin • Enhanced Edition").foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(status, systemImage: fixed ? "checkmark.circle.fill" : "circle.dashed")
                        .foregroundStyle(fixed ? Color.green : Color.primary).font(.headline)
                    Spacer()
                    if let patch = model.patch {
                        Text("Build \(patch.version)").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                Divider()
                HStack {
                    Text("Game location").fontWeight(.medium)
                    Spacer()
                    if model.games.count > 1 {
                        Menu("Detected games") {
                            ForEach(model.games, id: \.path) { url in
                                Button(url.path(percentEncoded: false)) {
                                    model.select(url)
                                }
                            }
                        }.fixedSize().controlSize(.small)
                    }
                    Button("Choose…", action: model.choose).controlSize(.small)
                }
                Text(model.game?.path(percentEncoded: false) ?? "Select the Steam or GOG game’s .app.")
                    .foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 12))
            if let error = model.message {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else if model.running {
                Text("Quit Divinity before changing the library, then click Refresh.")
            } else if model.game != nil {
                Text(fixed ? "Launch the game as usual. Restore Original removes the mouse fix." :
                    "Fix missed clicks and flickering tooltips. The app backs up the original library before patching it.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Refresh", systemImage: "arrow.clockwise") {
                    // Keep a manually selected copy unless it has disappeared.
                    model.games = Patcher.locate()
                    if model.game.map({ !FileManager.default.fileExists(atPath: $0.path) }) ?? true {
                        model.game = model.games.first
                    }
                    model.refresh()
                }
                Spacer()
                Button(fixed ? "Restore Original" : "Install Fix", action: model.change)
                    .buttonStyle(.borderedProminent)
                    .disabled(model.installed == nil || model.running || model.message != nil)
            }.controlSize(.large)
        }
        .padding(24).frame(width: 496, alignment: .leading)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refresh()
        }
    }
}

@main struct MouseFix: App {
    @StateObject var model = Model(games: Patcher.locate(), storage: Patcher.support)

    var body: some Scene {
        Window("DOS Mouse Fix", id: "main") {
            WindowContent(model: model)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
    }
}
