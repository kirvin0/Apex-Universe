// Native front end for the checkout-based macOS updater. The updater owns the
// install lock, package verification, running session and atomic build switch.
import AppKit

private func color(_ rgb: Int, alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

final class Backdrop: NSView {
    let hero = NSImage(named: "Aurora")
    let wordmark = NSImage(named: "Wordmark")

    override func draw(_ dirtyRect: NSRect) {
        color(0x0a0e14).setFill()
        bounds.fill()
        let scene = NSRect(x: 0, y: 90, width: 920, height: 421)
        NSGraphicsContext.saveGraphicsState()
        scene.clip()
        hero?.draw(in: NSRect(x: 181, y: 57, width: 790, height: 444))
        // Fit the supplied wordmark to the plate on the original studio render.
        NSGraphicsContext.saveGraphicsState()
        let plate = NSAffineTransform()
        plate.translateX(by: 357.7, yBy: 224.7)
        plate.rotate(byDegrees: -5.8)
        plate.concat()
        color(0x191e24).setFill()
        NSRect(x: -17, y: -7, width: 34, height: 14).fill()
        wordmark?.draw(in: NSRect(x: -16, y: -2.13, width: 32, height: 4.26))
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors: [color(0x0a0e14), color(0x0a0e14, alpha: 0)])?
            .draw(in: NSRect(x: 176, y: 90, width: 280, height: 421), angle: 0)
        NSGradient(colors: [color(0x0a0e14), color(0x0a0e14, alpha: 0)])?
            .draw(in: NSRect(x: 0, y: 90, width: 920, height: 155), angle: 90)
        NSGradient(colors: [color(0x0a0e14), color(0x0a0e14, alpha: 0)])?
            .draw(in: NSRect(x: 0, y: 362, width: 920, height: 149), angle: -90)
        NSGraphicsContext.restoreGraphicsState()
        wordmark?.draw(in: NSRect(x: 36, y: 362, width: 420, height: 56))
        color(0xffffff, alpha: 0.11).setFill()
        NSRect(x: 34, y: 91, width: 852, height: 1).fill()
    }
}

final class Launcher: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 511),
                          styleMask: [.titled,.closable,.miniaturizable,.fullSizeContentView],
                          backing: .buffered, defer: false)
    let view = Backdrop()
    let status = NSTextField(labelWithString: "")
    let version = NSTextField(labelWithString: "")
    let play = NSButton()
    let update = NSButton()
    let spinner = NSProgressIndicator()
    let store = URL(fileURLWithPath: Bundle.main.infoDictionary!["BuildStore"] as! String)
    let script = Bundle.main.infoDictionary!["GameScript"] as! String
    var running: Process?
    var log: URL { store.appendingPathComponent("launcher.log") }

    func label(_ field: NSTextField, _ rect: NSRect, _ size: CGFloat, _ ink: Int) {
        field.frame = rect
        field.font = .systemFont(ofSize: size, weight: .medium)
        field.textColor = color(ink)
        field.lineBreakMode = .byTruncatingTail
        view.addSubview(field)
    }

    func button(_ item: NSButton, _ text: String, _ symbol: String, _ action: Selector, _ rect: NSRect, primary: Bool = false) {
        item.frame = rect
        item.target = self
        item.action = action
        item.isBordered = false
        item.wantsLayer = true
        item.layer?.cornerRadius = 10
        item.layer?.backgroundColor = color(primary ? 0xfad361 : 0x232933).cgColor
        let ink = primary ? color(0x101318) : NSColor.white
        let title = NSMutableAttributedString()
        if let icon = NSImage(systemSymbolName:symbol, accessibilityDescription:nil) {
            let attachment = NSTextAttachment()
            let size: CGFloat = primary ? 16 : 14
            attachment.image = icon
            attachment.bounds = NSRect(x:0, y:-2, width:size, height:size)
            title.append(NSAttributedString(attachment:attachment))
        }
        title.append(NSAttributedString(string:"  " + text, attributes:[
            .font: NSFont.systemFont(ofSize:primary ? 18 : 14,weight:.semibold)]))
        title.addAttribute(.foregroundColor, value:ink, range:NSRange(location:0,length:title.length))
        item.attributedTitle = title
        item.contentTintColor = ink
        item.setAccessibilityLabel(text)
        view.addSubview(item)
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        window.title = "MOTERRAIN Launcher"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = view
        window.center()
        label(NSTextField(labelWithString:"AURORA  S1     /     STREET"), NSRect(x: 695,y: 111,width: 195,height: 18), 12, 0xd8e1ed)
        label(version, NSRect(x: 40,y: 316,width: 405,height: 25), 15, 0xc3cedd)
        label(status, NSRect(x: 40,y: 47,width: 393,height: 22), 15, 0xf0f4fa)
        spinner.frame = NSRect(x: 40, y: 24, width: 308, height: 10)
        spinner.style = .bar
        spinner.isIndeterminate = true
        spinner.isDisplayedWhenStopped = false
        view.addSubview(spinner)
        button(update,"Проверить обновления","arrow.clockwise",#selector(refresh), NSRect(x: 450,y: 20,width: 226,height: 53))
        button(play,"Играть","play.fill",#selector(start), NSRect(x: 690,y: 20,width: 196,height: 53),primary:true)
        button(NSButton(),"Сайт игры","safari",#selector(website),NSRect(x: 36,y: 124,width: 142,height: 38))
        button(NSButton(),"Журнал","doc.text",#selector(openLog),NSRect(x: 188,y: 124,width: 121,height: 38))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        refresh()
    }

    func state(_ message: String, busy: Bool) {
        let app = store.appendingPathComponent("current/MOTERRAIN.app")
        let installed = FileManager.default.isExecutableFile(atPath: app.appendingPathComponent("Contents/MacOS/MOTERRAIN").path)
        let v = Bundle(url:app.resolvingSymlinksInPath())?.infoDictionary?["CFBundleShortVersionString"] as? String
        #if arch(arm64)
        let hardware = "Apple Silicon"
        #else
        let hardware = "Intel"
        #endif
        version.stringValue = "macOS    /    " + hardware + (installed ? "    ·    " + (v ?? "") : "")
        status.stringValue = message
        if busy { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        for b in [play, update] {
            b.isEnabled = !busy && (b === update || installed)
            b.alphaValue = b.isEnabled ? 1 : 0.45
        }
    }

    @objc func refresh() { run(updateOnly:true) }
    @objc func start() { run(updateOnly:false) }
    @objc func website() { NSWorkspace.shared.open(URL(string:"https://moterrain.ru")!) }
    @objc func openLog() { NSWorkspace.shared.open(log) }

    func run(updateOnly: Bool) {
        guard running == nil else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath:"/usr/bin/python3")
        process.arguments = ["-u",script] + (updateOnly ? ["--update-only"] : [])
        process.environment = ProcessInfo.processInfo.environment.merging(["GIT_TERMINAL_PROMPT":"0"]) { _, new in new }
        state(updateOnly ? "Проверяем и устанавливаем обновления…" : "Игра запущена",busy:true)
        do {
            if !FileManager.default.fileExists(atPath:log.path) { FileManager.default.createFile(atPath:log.path,contents:nil) }
            let handle = try FileHandle(forWritingTo:log)
            try handle.seekToEnd()
            process.standardOutput = handle
            process.standardError = handle
            process.terminationHandler = { [weak self] finished in
                try? handle.close()
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.running = nil
                    let ok = finished.terminationStatus == 0
                    let success = updateOnly ? "Установлена последняя версия" : "Игра завершена"
                    self.state(ok ? success : "Операция не завершена. Откройте журнал.",busy:false)
                    if !updateOnly { self.window.makeKeyAndOrderFront(nil) }
                }
            }
            try process.run()
            running = process
            if !updateOnly { window.orderOut(nil) }
        } catch {
            state("Не удалось запустить обновление или игру",busy:false)
        }
    }

    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool) -> Bool {
        window.makeKeyAndOrderFront(nil)
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
}

let application = NSApplication.shared
let controller = Launcher()
application.setActivationPolicy(.regular)
application.delegate = controller
application.run()
