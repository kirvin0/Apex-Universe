// The Python updater owns the install lock, package verification and game session.
import AppKit

@main
final class Launcher: NSObject, NSApplicationDelegate {
    private let window = NSWindow(contentRect: NSRect(origin: .zero, size: LauncherView.size),
                                  styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
    private let view = LauncherView(fleet: Bundle.main.resourceURL!.appendingPathComponent("Fleet"),
                                    wordmark: NSImage(named: "Wordmark")!)
    private let store = URL(fileURLWithPath: Bundle.main.infoDictionary!["BuildStore"] as! String)
    private let script = Bundle.main.infoDictionary!["GameScript"] as! String
    private var running: Process?
    private var log: URL { store.appendingPathComponent("launcher.log") }

    static func main() {
        let application = NSApplication.shared
        let controller = Launcher()
        application.setActivationPolicy(.regular)
        application.delegate = controller
        withExtendedLifetime(controller) { application.run() }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        window.title = "MOTERRAIN Launcher"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.center()
        view.play.action = #selector(start)
        view.update.action = #selector(refresh)
        view.website.action = #selector(website)
        view.journal.action = #selector(openLog)
        for item in [view.play, view.update, view.website, view.journal] { item.target = self }
        view.play.keyEquivalent = "\r"
        view.play.keyEquivalentModifierMask = []
        view.update.keyEquivalent = "r"
        view.update.keyEquivalentModifierMask = [.command]
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        refresh()
    }

    private func show(_ phase: LauncherView.Phase) {
        let app = store.appendingPathComponent("current/MOTERRAIN.app").resolvingSymlinksInPath()
        let files = FileManager.default
        let installed = files.isExecutableFile(atPath: app.appendingPathComponent("Contents/MacOS/MOTERRAIN").path)
            && files.isReadableFile(atPath: app.appendingPathComponent("Contents/Resources/MOTERRAIN.pck").path)
        let version = Bundle(url: app)?.infoDictionary?["CFBundleShortVersionString"] as? String
        let state: LauncherView.Phase = !installed && phase == .upToDate ? .checkFailed : phase
        view.show(state, installed: installed, gameVersion: version)
    }

    @objc private func refresh() { run(updateOnly: true) }
    @objc private func start() { run(updateOnly: false) }
    @objc private func website() { NSWorkspace.shared.open(URL(string: "https://moterrain.ru")!) }
    @objc private func openLog() { NSWorkspace.shared.open(log) }

    private func run(updateOnly: Bool) {
        guard running == nil else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = ["-u", script] + (updateOnly ? ["--update-only"] : [])
        process.environment = ProcessInfo.processInfo.environment.merging(["GIT_TERMINAL_PROMPT":"0"]) { _, new in new }
        show(updateOnly ? .checking : .running)
        let success: LauncherView.Phase = updateOnly ? .upToDate : .ready
        let failure: LauncherView.Phase = updateOnly ? .checkFailed : .launchFailed
        do {
            if !FileManager.default.fileExists(atPath: log.path) {
                FileManager.default.createFile(atPath: log.path, contents: nil)
            }
            let handle = try FileHandle(forWritingTo: log)
            try handle.seekToEnd()
            process.standardOutput = handle
            process.standardError = handle
            process.terminationHandler = { [weak self] finished in
                try? handle.close()
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.running = nil
                    self.show(finished.terminationStatus == 0 ? success : failure)
                    if !updateOnly { self.window.makeKeyAndOrderFront(nil) }
                }
            }
            try process.run()
            running = process
            if !updateOnly { window.orderOut(nil) }
        } catch {
            show(failure)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window.makeKeyAndOrderFront(nil)
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
