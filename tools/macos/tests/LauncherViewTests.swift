// From the repository root, compile with LauncherView.swift and run the binary.
// Pass a directory as the first argument to save a preview of each state.
import AppKit

@main
struct LauncherViewTests {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: LauncherView.size),
                              styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        let suite = "LauncherViewTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let fleet = URL(fileURLWithPath: "art/installer/fleet")
        let wordmark = NSImage(contentsOfFile: "games/apex-grand-prix-godot/assets/brand/logo.png")!
        var seen = Set<String>()
        for _ in 0..<10 {
            _ = LauncherView(fleet: fleet, wordmark: wordmark, defaults: defaults)
            precondition(seen.insert(defaults.string(forKey: "lastShowcaseCar")!).inserted)
        }
        let view = LauncherView(fleet: fleet, wordmark: wordmark, defaults: defaults)
        window.contentView = view
        let states: [(LauncherView.Phase, Bool, Bool, Bool)] = [
            (.checking, true, false, false), (.upToDate, true, true, true),
            (.ready, true, true, true),
            (.running, true, false, false), (.launchFailed, true, true, true),
            (.checkFailed, true, true, true), (.checkFailed, false, true, false)
        ]
        var baseline: [NSRect]?
        for (phase, installed, canUpdate, canPlay) in states {
            view.show(phase, installed: installed, gameVersion: installed ? "2.0.14" : nil)
            view.layoutSubtreeIfNeeded()
            precondition(view.update.isEnabled == canUpdate && view.play.isEnabled == canPlay)
            precondition(view.website.isEnabled && view.journal.isEnabled)
            let buttons = [view.website, view.journal, view.update, view.play]
            if phase == .upToDate {
                precondition(view.version.stringValue.contains("2.0.14"))
                for button in buttons {
                    let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
                    precondition(view.hitTest(point) === button)
                }
            }
            let frames = buttons.map { $0.convert($0.bounds, to: view) }
            precondition(frames.allSatisfy { view.bounds.contains($0) && !$0.isEmpty })
            precondition(frames[0].midY == frames[1].midY && frames[0].maxX < frames[1].minX)
            precondition(frames[2].midY == frames[3].midY && frames[2].maxX < frames[3].minX)
            precondition(frames[1].maxX == frames[3].maxX)
            precondition(baseline == nil || baseline == frames)
            baseline = frames
            let status = view.status.convert(view.status.bounds, to: view)
            let version = view.version.convert(view.version.bounds, to: view)
            let info = status.union(version)
            precondition(info.maxX < frames[2].minX && abs(info.midY - frames[2].midY) <= 1)
            precondition(status.minX == version.minX && version.maxY < status.minY)
            for label in [view.status, view.version] {
                precondition(!label.stringValue.isEmpty && label.bounds.width >= label.intrinsicContentSize.width - 1)
            }
            let name = installed ? String(describing: phase) : "uninstalled"
            if let output = CommandLine.arguments.dropFirst().first {
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width),
                                           pixelsHigh: Int(view.bounds.height), bitsPerSample: 8, samplesPerPixel: 4,
                                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                           bytesPerRow: 0, bitsPerPixel: 0)!
                view.cacheDisplay(in: view.bounds, to: rep)
                let url = URL(fileURLWithPath: output).appendingPathComponent(name + ".png")
                try rep.representation(using: .png, properties: [:])!.write(to: url)
            }
            print("OK", name)
        }
    }
}
