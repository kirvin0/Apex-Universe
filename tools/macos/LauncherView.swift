import AppKit

private func color(_ rgb: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

// Measure the SF Symbol at its natural aspect ratio and center it with the label.
// A separate image slot in a borderless AppKit button hugs the edge of the frame.
final class LauncherButton: NSButton {
    enum Style { case link, secondary, play }
    private let style: Style
    private let glyph: NSImage
    private var tracking: NSTrackingArea?
    private var hovered = false { didSet { needsDisplay = true } }

    init(_ text: String, _ symbol: String, style: Style, width: CGFloat) {
        self.style = style
        let size: CGFloat = style == .link ? 13 : (style == .play ? 17 : 15)
        let ink = style == .play ? color(0x17130E) : NSColor.white
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
            .applying(.init(paletteColors: [ink]))
        glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!
            .withSymbolConfiguration(config)!
        super.init(frame: .zero)
        isBordered = false
        title = text
        setAccessibilityLabel(text)
        attributedTitle = NSAttributedString(string: text, attributes: [
            .foregroundColor: ink,
            .font: NSFont.systemFont(ofSize: size, weight: style == .play ? .bold : .semibold)
        ])
        widthAnchor.constraint(equalToConstant: width).isActive = true
        heightAnchor.constraint(equalToConstant: style == .link ? 34 : 52).isActive = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func resetCursorRects() {
        if isEnabled { addCursorRect(bounds, cursor: .pointingHand) }
    }

    private var shape: NSBezierPath {
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
    }

    override func drawFocusRingMask() { shape.fill() }
    override var focusRingMaskBounds: NSRect { bounds }

    override func draw(_ dirtyRect: NSRect) {
        let active = isEnabled && hovered
        let pressed = isEnabled && isHighlighted
        let fill: NSColor
        switch style {
        case .play: fill = color(pressed ? 0xEF772B : active ? 0xFFA45B : 0xFF8D3A)
        case .secondary: fill = color(pressed ? 0x171B20 : active ? 0x303640 : 0x20252D)
        case .link: fill = color(0x10141B, pressed ? 0.96 : active ? 0.89 : 0.70)
        }
        let outline = shape
        fill.setFill()
        outline.fill()
        color(0xFFFFFF, active ? 0.28 : 0.12).setStroke()
        outline.stroke()
        let label = attributedTitle
        let size = label.size()
        let gap: CGFloat = style == .link ? 6 : 9
        let x = (bounds.width - glyph.size.width - gap - size.width) / 2
        let y = bounds.midY + (pressed ? 1 : 0)
        glyph.draw(in: NSRect(origin: NSPoint(x: x, y: y - glyph.size.height / 2), size: glyph.size),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        label.draw(at: NSPoint(x: x + glyph.size.width + gap, y: y - size.height / 2))
    }
}

final class LauncherView: NSView {
    enum Phase {
        case checking, upToDate, ready, running, checkFailed, launchFailed
    }

    static let size = NSSize(width: 945, height: 524)
    private static let footer: CGFloat = 104
    private static let margin: CGFloat = 34
    private let hero: NSImage
    private let caption: String
    private struct Car: Decodable {
        let id, name, klass: String
    }
    private let wordmark: NSImage
    let website = LauncherButton("Сайт игры", "arrow.up.right", style: .link, width: 117)
    let journal = LauncherButton("Журнал", "doc.text", style: .link, width: 101)
    let update = LauncherButton("Проверить обновления", "arrow.clockwise", style: .secondary, width: 240)
    let play = LauncherButton("Играть", "play.fill", style: .play, width: 198)
    let status = NSTextField(labelWithString: "")
    let version = NSTextField(labelWithString: "")
    private let indicator = NSImageView()
    private let spinner = NSProgressIndicator()

    init(fleet: URL, wordmark: NSImage, defaults: UserDefaults = .standard) {
        let previous = defaults.string(forKey: "lastShowcaseCar")
        let cars = (try? JSONDecoder().decode([Car].self, from: Data(contentsOf: fleet.appendingPathComponent("cars.json")))) ?? []
        let start = cars.firstIndex(where: { $0.id == previous }).map { $0 + 1 } ?? cars.indices.randomElement() ?? 0
        var photo: NSImage?
        var label = ""
        for offset in cars.indices {
            let car = cars[(start + offset) % cars.count]
            guard let image = NSImage(contentsOf: fleet.appendingPathComponent(car.id + ".jpg")) else { continue }
            photo = image
            label = (car.name + "   /   " + car.klass).uppercased()
            defaults.set(car.id, forKey: "lastShowcaseCar")
            break
        }
        self.hero = photo ?? NSImage(size: Self.size)
        self.caption = label
        self.wordmark = wordmark
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        let links = NSStackView(views: [website, journal])
        links.spacing = 8
        let actions = NSStackView(views: [update, play])
        actions.spacing = 12

        status.font = .systemFont(ofSize: 16, weight: .semibold)
        status.textColor = .white
        version.font = .systemFont(ofSize: 13, weight: .medium)
        version.textColor = color(0xA3ADBC)
        let info = NSStackView(views: [status, version])
        info.orientation = .vertical
        info.alignment = .leading
        info.spacing = 5

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        for v in [links, actions, info, spinner, indicator] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        let center = Self.footer / 2
        NSLayoutConstraint.activate([
            links.topAnchor.constraint(equalTo: topAnchor, constant: 32),
            links.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.margin),
            actions.trailingAnchor.constraint(equalTo: links.trailingAnchor),
            actions.centerYAnchor.constraint(equalTo: bottomAnchor, constant: -center),
            info.centerYAnchor.constraint(equalTo: actions.centerYAnchor),
            info.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.margin + 28),
            info.trailingAnchor.constraint(lessThanOrEqualTo: actions.leadingAnchor, constant: -12),
            indicator.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.margin),
            indicator.centerYAnchor.constraint(equalTo: status.centerYAnchor),
            indicator.widthAnchor.constraint(equalToConstant: 18),
            indicator.heightAnchor.constraint(equalToConstant: 18),
            spinner.centerXAnchor.constraint(equalTo: indicator.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: indicator.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ phase: Phase, installed: Bool, gameVersion: String?) {
        let busy = phase == .checking || phase == .running
        let failed = phase == .checkFailed || phase == .launchFailed
        switch phase {
        case .checking: status.stringValue = "Проверяем обновления…"
        case .upToDate: status.stringValue = "Установлена последняя версия"
        case .ready: status.stringValue = "Готово к игре"
        case .running: status.stringValue = "Игра запущена"
        case .checkFailed: status.stringValue = "Не удалось обновить игру"
        case .launchFailed: status.stringValue = "Не удалось запустить игру"
        }
        #if arch(arm64)
        let hardware = "Apple Silicon"
        #else
        let hardware = "Intel"
        #endif
        var details = ["macOS", hardware]
        if installed, let gameVersion, !gameVersion.isEmpty { details.insert("Версия " + gameVersion, at: 0) }
        version.stringValue = failed ? "Подробности в журнале" : details.joined(separator: "  ·  ")
        let symbol = failed ? "exclamationmark.circle.fill" : "checkmark.circle.fill"
        indicator.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        indicator.contentTintColor = color(failed ? 0xFFAB61 : 0x5BDBAF)
        indicator.isHidden = busy
        if busy { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        update.isEnabled = !busy
        play.isEnabled = !busy && installed
        for button in [update, play] {
            button.alphaValue = button.isEnabled ? 1 : 0.47
            window?.invalidateCursorRects(for: button)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let scene = NSRect(x: 0, y: Self.footer, width: bounds.width, height: bounds.height - Self.footer)
        color(0x0F1217).setFill()
        bounds.fill()
        NSGraphicsContext.current?.imageInterpolation = .high
        let scale = max(scene.width / hero.size.width, scene.height / hero.size.height)
        let crop = NSRect(x: (hero.size.width - scene.width / scale) / 2,
                          y: (hero.size.height - scene.height / scale) / 2,
                          width: scene.width / scale, height: scene.height / scale)
        hero.draw(in: scene, from: crop, operation: .sourceOver, fraction: 1)
        let shade = color(0x070C14)
        NSGradient(starting: shade.withAlphaComponent(0.64), ending: shade.withAlphaComponent(0))?
            .draw(in: NSRect(x: 0, y: scene.minY, width: scene.width * 0.5, height: scene.height), angle: 0)
        NSGradient(starting: shade.withAlphaComponent(0.7), ending: shade.withAlphaComponent(0))?
            .draw(in: NSRect(x: 0, y: scene.minY, width: scene.width, height: 72), angle: 90)
        NSGradient(starting: shade.withAlphaComponent(0.37), ending: shade.withAlphaComponent(0))?
            .draw(in: NSRect(x: 0, y: scene.maxY - 86, width: scene.width, height: 86), angle: -90)
        let width: CGFloat = 298
        wordmark.draw(in: NSRect(x: Self.margin - 5, y: scene.maxY - 177,
                                 width: width, height: width * wordmark.size.height / wordmark.size.width))
        let y = scene.minY + 29
        color(0xFF8D3A).setFill()
        for i in 0..<3 {
            let x = Self.margin + CGFloat(i) * 7
            let stripe = NSBezierPath()
            stripe.move(to: NSPoint(x: x, y: y))
            stripe.relativeLine(to: NSPoint(x: 5, y: 11))
            stripe.relativeLine(to: NSPoint(x: 4, y: 0))
            stripe.relativeLine(to: NSPoint(x: -5, y: -11))
            stripe.close()
            stripe.fill()
        }
        NSAttributedString(string: caption, attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .bold), .kern: 1.35, .foregroundColor: color(0xE1E7EF)
        ]).draw(at: NSPoint(x: Self.margin + 33, y: y - 1))
        color(0xFFFFFF, 0.10).setFill()
        NSRect(x: 0, y: scene.minY, width: scene.width, height: 1).fill()
    }
}
