// Стикеры: ⌃⌥S открывает окно с GIF из ~/Stickers, клик или Enter прикрепляет стикер к сообщению.
import AppKit
import Carbon.HIToolbox

let dir = ProcessInfo.processInfo.environment["STICKERS_DIR"].map { URL(fileURLWithPath: $0) }
    ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Stickers")
let exts: Set<String> = ["gif", "png", "jpg", "jpeg", "webp"]
let W: CGFloat = 560, pad: CGFloat = 16, gap: CGFloat = 8, cols = 5
let cell = (W - 2 * pad - CGFloat(cols - 1) * gap) / CGFloat(cols)
let headerH: CGFloat = 48, footerH: CGFloat = 44, bannerH: CGFloat = 56, maxH: CGFloat = 640

// Строки в коде английские, русский перевод в Resources/ru.lproj. Язык выбирается в меню, по умолчанию английский.
var langBundle = Bundle.main
func L(_ s: String) -> String { langBundle.localizedString(forKey: s, value: s, table: nil) }
func setLanguage(_ code: String) {
    langBundle = Bundle.main.path(forResource: code, ofType: "lproj").flatMap { Bundle(path: $0) } ?? Bundle.main
}

// Избранное и недавние храним по имени файла. С тестовой папкой (STICKERS_DIR) — в отдельном домене, чтобы не трогать настоящие.
enum Prefs {
    static let store = ProcessInfo.processInfo.environment["STICKERS_DIR"] == nil
        ? UserDefaults.standard : UserDefaults(suiteName: "local.stickers.test")!
    static var favs: [String] {
        get { store.stringArray(forKey: "favs") ?? [] }
        set { store.set(newValue, forKey: "favs") }
    }
    static var recent: [String] {
        get { store.stringArray(forKey: "recent") ?? [] }
        set { store.set(newValue, forKey: "recent") }
    }
    static var lang: String {
        get { store.string(forKey: "lang") ?? "en" }
        set { store.set(newValue, forKey: "lang") }
    }
}

class Flipped: NSView { override var isFlipped: Bool { true } }

// Кнопка срабатывает с первого клика, даже если окно ещё не в фокусе.
final class Button: NSButton { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }

final class Dashed: Flipped {
    init(frame: NSRect, color: NSColor, fill: NSColor) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.backgroundColor = fill.cgColor
        let shape = CAShapeLayer()
        shape.path = CGPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), cornerWidth: 11, cornerHeight: 11, transform: nil)
        shape.fillColor = nil
        shape.strokeColor = color.cgColor
        shape.lineWidth = 2
        shape.lineDashPattern = [6, 4]
        layer?.addSublayer(shape)
    }
    required init?(coder: NSCoder) { nil }
}

// Всё окно принимает GIF, перетащенные из Finder или браузера.
final class DropView: Flipped {
    var onDrop: ([URL]) -> Void = { _ in }
    var overlay: NSView?

    private func files(_ info: NSDraggingInfo) -> [URL] {
        guard info.draggingSource == nil else { return [] } // стикер, вытащенный из этого же окна, не копируем
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return urls.filter { exts.contains($0.pathExtension.lowercased()) }
    }
    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        guard !files(info).isEmpty else { return [] }
        overlay?.isHidden = false
        return .copy
    }
    override func draggingExited(_ info: NSDraggingInfo?) { overlay?.isHidden = true }
    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        overlay?.isHidden = true
        let urls = files(info)
        if !urls.isEmpty { onDrop(urls) }
        return !urls.isEmpty
    }
}

final class Tile: NSView, NSDraggingSource {
    let url: URL
    var row = 0, col = 0
    var onPick: (URL) -> Void = { _ in }
    var onStar: (URL) -> Void = { _ in }
    private let star = Button()
    private var dragged = false
    private var downAt = NSPoint.zero
    var selected = false { didSet { layer?.borderWidth = selected ? 2.5 : 0 } }

    // fav == nil: без звёздочки (ряд недавних).
    init(url: URL, fav: Bool?) {
        self.url = url
        super.init(frame: NSRect(x: 0, y: 0, width: cell, height: cell))
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.05).cgColor
        layer?.borderColor = NSColor.controlAccentColor.cgColor
        toolTip = url.deletingPathExtension().lastPathComponent
        let img = NSImageView(frame: bounds.insetBy(dx: 6, dy: 6))
        img.image = NSImage(contentsOf: url)
        img.animates = true
        img.imageScaling = .scaleProportionallyUpOrDown
        addSubview(img)
        guard let fav else { return }
        star.frame = NSRect(x: cell - 32, y: cell - 32, width: 28, height: 28)
        star.isBordered = false
        star.wantsLayer = true
        star.layer?.cornerRadius = 14
        star.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.92).cgColor
        star.image = NSImage(systemSymbolName: fav ? "star.fill" : "star", accessibilityDescription: L(fav ? "Remove from Favorites" : "Add to Favorites"))
        star.contentTintColor = fav ? .systemOrange : .secondaryLabelColor
        star.target = self
        star.action = #selector(starClicked)
        addSubview(star)
    }
    required init?(coder: NSCoder) { nil }

    @objc private func starClicked() { onStar(url) }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit === star ? star : self
    }
    override func mouseDown(with event: NSEvent) {
        dragged = false
        downAt = event.locationInWindow
    }
    override func mouseUp(with event: NSEvent) { if !dragged { onPick(url) } }
    // Перетаскивание начинается только после сдвига на 5 px: дрожание пальца на трекпаде остаётся кликом.
    override func mouseDragged(with event: NSEvent) {
        let p = event.locationInWindow
        guard !dragged, hypot(p.x - downAt.x, p.y - downAt.y) > 5 else { return }
        dragged = true
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(bounds, contents: NSImage(contentsOf: url))
        beginDraggingSession(with: [item], event: event, source: self)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
}

@MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    // Окно как у Spotlight: забирает клавиатуру, не активируя приложение. Активацию macOS может отклонить,
    // а такому окну она не нужна, поэтому оно открывается всегда, и Slack остаётся активным для вставки.
    let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: W, height: 400),
                        styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
    let root = DropView()
    var status: NSStatusItem!
    var prev: NSRunningApplication?
    var tiles: [Tile] = []
    var sel = 0
    private var mouseUpMonitor: Any?

    func applicationDidFinishLaunching(_ n: Notification) {
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { panel.standardWindowButton(b)?.isHidden = true }
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.animationBehavior = .utilityWindow // мягкое появление вместо «зума»
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentView = root
        root.registerForDraggedTypes([.fileURL])
        root.onDrop = { [weak self] in
            self?.importFiles($0)
            self?.panel.makeKeyAndOrderFront(nil)
        }

        setLanguage(Prefs.lang)
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        buildMenu()

        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.key(e) ?? e }
        registerHotKey()
        if snapshotIfAsked() { return }
        // Запуск из Spotlight, Finder или Launchpad сразу показывает окно; запуск при входе в систему — нет.
        let atLogin = NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        if !atLogin { show() }
    }

    // Повторный запуск уже работающего приложения (Spotlight, двойной клик в Finder).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return false
    }

    func buildMenu() {
        status.button?.image = NSImage(systemSymbolName: "face.smiling", accessibilityDescription: L("Stickers"))
        let menu = NSMenu()
        let open = menu.addItem(withTitle: L("Open"), action: #selector(show), keyEquivalent: "s")
        open.keyEquivalentModifierMask = [.control, .option]
        open.target = self
        menu.addItem(withTitle: L("Open Stickers Folder"), action: #selector(openDir), keyEquivalent: "").target = self
        let langs = NSMenu()
        for (code, name) in [("en", "English"), ("ru", "Русский")] {
            let i = langs.addItem(withTitle: name, action: #selector(pickLanguage(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = code
            i.state = code == Prefs.lang ? .on : .off
        }
        menu.addItem(withTitle: L("Language"), action: nil, keyEquivalent: "").submenu = langs
        menu.addItem(.separator())
        menu.addItem(withTitle: L("Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
        status.menu = menu
    }

    @objc func pickLanguage(_ item: NSMenuItem) {
        guard let code = item.representedObject as? String else { return }
        Prefs.lang = code
        setLanguage(code)
        buildMenu()
        if panel.isVisible { reload() }
    }

    // MARK: окно

    @objc func toggle() {
        if panel.isVisible { hide() } else { show() }
    }

    @objc func show() {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { prev = front }
        if !panel.isVisible {
            reload()
            panel.center()
        }
        panel.makeKeyAndOrderFront(nil)
    }

    // Esc, ⌃⌥S, выбор стикера: закрываем и возвращаем фокус туда, где писали.
    func hide() {
        panel.orderOut(nil)
        prev?.activate()
    }

    // Клик мимо окна закрывает его. Если кнопка мыши ещё зажата, возможно, GIF тащат из Finder в окно:
    // тогда решаем после отпускания, и если файл бросили в окно, оно снова в фокусе и остаётся.
    func windowDidResignKey(_ n: Notification) {
        guard panel.isVisible else { return }
        guard NSEvent.pressedMouseButtons & 1 != 0 else { panel.orderOut(nil); return }
        guard mouseUpMonitor == nil else { return }
        mouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            guard let self else { return }
            if let m = self.mouseUpMonitor { NSEvent.removeMonitor(m) }
            self.mouseUpMonitor = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                if !self.panel.isKeyWindow { self.panel.orderOut(nil) }
            }
        }
    }

    @objc func openDir() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    func key(_ e: NSEvent) -> NSEvent? {
        guard panel.isKeyWindow else { return e }
        switch Int(e.keyCode) {
        case kVK_Escape: hide()
        case kVK_Return, kVK_ANSI_KeypadEnter: if tiles.indices.contains(sel) { pick(tiles[sel].url) }
        case kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow: move(Int(e.keyCode))
        default: return e
        }
        return nil
    }

    func move(_ key: Int) {
        guard tiles.indices.contains(sel) else { return }
        let cur = tiles[sel]
        switch key {
        case kVK_LeftArrow: select(max(0, sel - 1))
        case kVK_RightArrow: select(min(tiles.count - 1, sel + 1))
        default:
            let row = tiles.indices.filter { tiles[$0].row == cur.row + (key == kVK_DownArrow ? 1 : -1) }
            select(row.first { tiles[$0].col == cur.col } ?? row.last ?? sel)
        }
    }

    func select(_ i: Int) {
        guard tiles.indices.contains(i) else { return }
        if tiles.indices.contains(sel) { tiles[sel].selected = false }
        sel = i
        tiles[i].selected = true
        tiles[i].scrollToVisible(tiles[i].bounds.insetBy(dx: -4, dy: -4))
    }

    // MARK: стикеры

    // Сначала избранные (в порядке добавления в избранное), потом остальные, новые первыми.
    func stickers() -> [URL] {
        let d = dir.resolvingSymlinksInPath()
        let files = ((try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: [.addedToDirectoryDateKey])) ?? [])
            .filter { exts.contains($0.pathExtension.lowercased()) }
        func added(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.addedToDirectoryDateKey]))?.addedToDirectoryDate ?? .distantPast }
        let favs = Prefs.favs
        return favs.compactMap { f in files.first { $0.lastPathComponent == f } }
            + files.filter { !favs.contains($0.lastPathComponent) }.sorted { added($0) > added($1) }
    }

    func pick(_ url: URL) {
        let name = url.lastPathComponent
        Prefs.recent = Array(([name] + Prefs.recent.filter { $0 != name }).prefix(cols))
        // Кладём файл, как Finder по ⌘C, поэтому GIF остаётся анимированным.
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([url as NSURL])
        hide()
        guard AXIsProcessTrusted() else { return } // без «Универсального доступа» только копируем, ⌘V руками
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            let src = CGEventSource(stateID: .combinedSessionState)
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: down)
                e?.flags = .maskCommand
                e?.post(tap: .cghidEventTap)
            }
        }
    }

    func toggleFav(_ url: URL) {
        let n = url.lastPathComponent
        if Prefs.favs.contains(n) { Prefs.favs.removeAll { $0 == n } } else { Prefs.favs.append(n) }
        DispatchQueue.main.async { self.reload(keep: url) } // не пересобираем окно, пока кнопка ещё в обработке клика
    }

    func importFiles(_ urls: [URL]) {
        let d = dir.resolvingSymlinksInPath()
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        for u in urls where u.deletingLastPathComponent().resolvingSymlinksInPath() != d {
            var dest = d.appendingPathComponent(u.lastPathComponent)
            var n = 2
            while FileManager.default.fileExists(atPath: dest.path) {
                dest = d.appendingPathComponent("\(u.deletingPathExtension().lastPathComponent) \(n).\(u.pathExtension)")
                n += 1
            }
            try? FileManager.default.copyItem(at: u, to: dest)
        }
        reload()
    }

    func contextMenu(_ url: URL) -> NSMenu {
        let m = NSMenu()
        let fav = Prefs.favs.contains(url.lastPathComponent)
        let items: [(String, Selector)] = [
            (L(fav ? "Remove from Favorites" : "Add to Favorites"), #selector(menuFav(_:))),
            (L("Show in Finder"), #selector(menuReveal(_:))),
        ]
        for (title, action) in items {
            let i = m.addItem(withTitle: title, action: action, keyEquivalent: "")
            i.target = self
            i.representedObject = url
        }
        m.addItem(.separator())
        let del = m.addItem(withTitle: L("Move to Trash"), action: #selector(menuDelete(_:)), keyEquivalent: "")
        del.target = self
        del.representedObject = url
        del.attributedTitle = NSAttributedString(string: L("Move to Trash"), attributes: [.foregroundColor: NSColor.systemRed, .font: NSFont.menuFont(ofSize: 0)])
        return m
    }
    @objc func menuFav(_ i: NSMenuItem) { if let u = i.representedObject as? URL { toggleFav(u) } }
    @objc func menuReveal(_ i: NSMenuItem) { if let u = i.representedObject as? URL { NSWorkspace.shared.activateFileViewerSelecting([u]) } }
    // Удаление — в Корзину, оттуда можно вернуть.
    @objc func menuDelete(_ i: NSMenuItem) {
        guard let u = i.representedObject as? URL else { return }
        try? FileManager.default.trashItem(at: u, resultingItemURL: nil)
        Prefs.favs.removeAll { $0 == u.lastPathComponent }
        Prefs.recent.removeAll { $0 == u.lastPathComponent }
        reload()
    }

    @objc func askAccess() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    // MARK: вёрстка

    // ponytail: окно пересобирается целиком при каждом открытии; при сотнях стикеров кэшировать плитки.
    func reload(keep: URL? = nil) {
        panel.effectiveAppearance.performAsCurrentDrawingAppearance { build() }
        select(keep.flatMap { k in tiles.lastIndex { $0.url == k } } ?? 0)
    }

    func build() {
        root.subviews = []
        tiles = []
        sel = 0
        let all = stickers()
        let byName = Dictionary(all.map { ($0.lastPathComponent, $0) }, uniquingKeysWith: { a, _ in a })
        let recent = Prefs.recent.compactMap { byName[$0] }
        let favs = Set(Prefs.favs)
        let trusted = AXIsProcessTrusted()

        put(label(L("Stickers"), size: 15, weight: .semibold, color: .labelColor), pad, 15)
        let folder = Button(image: symbol("folder", L("Open stickers folder")), target: self, action: #selector(openDir))
        folder.isBordered = false
        folder.frame = NSRect(x: W - 42, y: 8, width: 32, height: 32)
        root.addSubview(folder)
        let hk = keycap("⌃⌥S")
        put(hk, W - 50 - hk.frame.width, 15)
        line(headerH - 1)
        var y = headerH

        if all.isEmpty {
            emptyState(y)
            y += 360 + 2 * pad
        } else {
            var row = 0
            if !recent.isEmpty {
                let clock = NSImageView(image: symbol("clock", nil))
                clock.contentTintColor = .secondaryLabelColor
                clock.frame = NSRect(x: pad, y: y + 13, width: 13, height: 13)
                root.addSubview(clock)
                put(label(L("Recent")), pad + 18, y + 12)
                y += 36
                for (i, url) in recent.enumerated() {
                    put(tile(url, fav: nil, row: 0, col: i), pad + CGFloat(i) * (cell + gap), y)
                }
                y += cell + 8
                row = 1
            }
            let allLabel = label(L("All Stickers"))
            put(allLabel, pad, y + 8)
            put(label("\(all.count)", weight: .regular, color: .tertiaryLabelColor), pad + allLabel.frame.width + 6, y + 8)
            y += 32
            let rows = (all.count + cols - 1) / cols
            let doc = Flipped(frame: NSRect(x: 0, y: 0, width: W, height: CGFloat(rows) * (cell + gap) - gap + 8))
            for (i, url) in all.enumerated() {
                let t = tile(url, fav: favs.contains(url.lastPathComponent), row: row + i / cols, col: i % cols)
                t.setFrameOrigin(NSPoint(x: pad + CGFloat(i % cols) * (cell + gap), y: 4 + CGFloat(i / cols) * (cell + gap)))
                doc.addSubview(t)
            }
            let scroll = NSScrollView(frame: NSRect(x: 0, y: y, width: W,
                                                    height: min(doc.frame.height, maxH - y - footerH - (trusted ? 0 : bannerH))))
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = true
            scroll.autohidesScrollers = true
            scroll.documentView = doc
            root.addSubview(scroll)
            y += scroll.frame.height + 4
        }

        let bodyBottom = y
        if !trusted { banner(y); y += bannerH }
        if !all.isEmpty { footer(y); y += footerH }
        dropOverlay(NSRect(x: 12, y: headerH + 12, width: W - 24, height: bodyBottom - headerH - 24))
        // Открытое окно меняет высоту вниз, верхний край остаётся на месте и не прыгает.
        let top = panel.frame.maxY
        panel.setContentSize(NSSize(width: W, height: y))
        if panel.isVisible { panel.setFrameTopLeftPoint(NSPoint(x: panel.frame.minX, y: top)) }
    }

    func emptyState(_ y: CGFloat) {
        let box = Dashed(frame: NSRect(x: pad, y: y + pad, width: W - 2 * pad, height: 360), color: .separatorColor, fill: .clear)
        root.addSubview(box)
        for (i, c) in [NSColor.systemOrange, .systemBlue, .systemGreen].enumerated() {
            let s = NSView(frame: NSRect(x: box.frame.width / 2 - 92 + CGFloat(i) * 64, y: 70, width: 56, height: 56))
            s.wantsLayer = true
            s.layer?.cornerRadius = 10
            s.layer?.backgroundColor = c.withAlphaComponent(0.2).cgColor
            s.frameCenterRotation = [-8, 0, 8][i]
            box.addSubview(s)
        }
        let title = label(L("Add Your Stickers"), size: 20, weight: .semibold, color: .labelColor)
        title.setFrameOrigin(NSPoint(x: (box.frame.width - title.frame.width) / 2, y: 150))
        box.addSubview(title)
        let body = NSTextField(wrappingLabelWithString: L("Drag GIFs into this window or put them in ~/Stickers. They'll show up here right away.")
            .replacingOccurrences(of: "~/", with: "~/\u{2060}")) // не рвём ~/Stickers переносом строки
        body.font = .systemFont(ofSize: 14)
        body.textColor = .secondaryLabelColor
        body.alignment = .center
        body.frame = NSRect(x: (box.frame.width - 340) / 2, y: 186, width: 340, height: 40)
        box.addSubview(body)
        let open = Button(title: L("Open Folder"), image: symbol("folder", nil), target: self, action: #selector(openDir))
        open.bezelStyle = .push
        open.sizeToFit()
        open.setFrameOrigin(NSPoint(x: (box.frame.width - open.frame.width) / 2, y: 244))
        box.addSubview(open)
    }

    func banner(_ y: CGFloat) {
        line(y)
        let bg = NSView(frame: NSRect(x: 0, y: y + 1, width: W, height: bannerH - 1))
        bg.wantsLayer = true
        bg.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.04).cgColor
        root.addSubview(bg)
        let icon = NSImageView(image: symbol("info.circle", nil))
        icon.contentTintColor = .secondaryLabelColor
        icon.frame = NSRect(x: pad, y: y + 19, width: 18, height: 18)
        root.addSubview(icon)
        let text = NSTextField(wrappingLabelWithString: L("Allow Device Control and Data Access so stickers attach on their own. Until then they're only copied — paste with ⌘V."))
        text.font = .systemFont(ofSize: 12)
        text.textColor = .secondaryLabelColor
        text.frame = NSRect(x: pad + 26, y: y + 9, width: W - 2 * pad - 26 - 116, height: 40)
        root.addSubview(text)
        let b = Button(title: L("Allow"), target: self, action: #selector(askAccess))
        b.bezelStyle = .push
        b.sizeToFit()
        put(b, W - pad - b.frame.width, y + (bannerH - b.frame.height) / 2)
    }

    func footer(_ y: CGFloat) {
        line(y)
        var x = pad
        for (k, t) in [("↵", "attach"), ("← →", "select"), ("Esc", "close")] {
            let kc = keycap(k)
            put(kc, x, y + 13)
            x += kc.frame.width + 5
            let l = label(L(t), weight: .regular)
            put(l, x, y + 14)
            x += l.frame.width + 14
        }
        let hint = label(L("Drop GIFs to add"), weight: .regular)
        put(hint, W - pad - hint.frame.width, y + 14)
    }

    func dropOverlay(_ frame: NSRect) {
        let ov = Dashed(frame: frame, color: .controlAccentColor, fill: NSColor.windowBackgroundColor.withAlphaComponent(0.92))
        let icon = NSImageView(image: symbol("square.and.arrow.down", nil))
        icon.symbolConfiguration = .init(pointSize: 30, weight: .regular)
        icon.contentTintColor = .controlAccentColor
        icon.frame = NSRect(x: (frame.width - 40) / 2, y: frame.height / 2 - 60, width: 40, height: 40)
        ov.addSubview(icon)
        let t1 = label(L("Drop to add"), size: 18, weight: .semibold, color: .controlAccentColor)
        t1.setFrameOrigin(NSPoint(x: (frame.width - t1.frame.width) / 2, y: frame.height / 2 - 10))
        ov.addSubview(t1)
        let t2 = label(L("Files are copied to ~/Stickers"), size: 13, weight: .regular)
        t2.setFrameOrigin(NSPoint(x: (frame.width - t2.frame.width) / 2, y: frame.height / 2 + 18))
        ov.addSubview(t2)
        ov.isHidden = true
        root.addSubview(ov)
        root.overlay = ov
    }

    func tile(_ url: URL, fav: Bool?, row: Int, col: Int) -> Tile {
        let t = Tile(url: url, fav: fav)
        t.row = row
        t.col = col
        t.onPick = { [weak self] in self?.pick($0) }
        t.onStar = { [weak self] in self?.toggleFav($0) }
        t.menu = contextMenu(url)
        tiles.append(t)
        return t
    }

    func symbol(_ name: String, _ description: String?) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: description) ?? NSImage()
    }

    func label(_ s: String, size: CGFloat = 12, weight: NSFont.Weight = .medium, color: NSColor = .secondaryLabelColor) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        l.sizeToFit()
        return l
    }

    func keycap(_ s: String) -> NSTextField {
        let l = label(s, size: 11, weight: .regular, color: .labelColor)
        l.alignment = .center
        l.frame.size = NSSize(width: l.frame.width + 10, height: l.frame.height + 2)
        l.wantsLayer = true
        l.layer?.cornerRadius = 5
        l.layer?.borderWidth = 1
        l.layer?.borderColor = NSColor.separatorColor.cgColor
        return l
    }

    func put(_ v: NSView, _ x: CGFloat, _ y: CGFloat) {
        v.setFrameOrigin(NSPoint(x: x, y: y))
        root.addSubview(v)
    }

    func line(_ y: CGFloat) {
        let v = NSView(frame: NSRect(x: 0, y: y, width: W, height: 1))
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.separatorColor.cgColor
        root.addSubview(v)
    }

    // MARK: горячая клавиша ⌃⌥S

    func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, ctx in
            MainActor.assumeIsolated { Unmanaged<App>.fromOpaque(ctx!).takeUnretainedValue().toggle() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(kVK_ANSI_S), UInt32(controlKey | optionKey),
                            EventHotKeyID(signature: OSType(0x53544B52), id: 1), GetApplicationEventTarget(), 0, &ref)
    }

    // Проверка вёрстки без экрана: `Stickers --snapshot out.png` рисует окно в PNG и выходит.
    func snapshotIfAsked() -> Bool {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return false }
        show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard let frame = self.root.superview, let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { exit(1) }
            frame.cacheDisplay(in: frame.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[i + 1]))
            NSApp.terminate(nil)
        }
        return true
    }
}

MainActor.assumeIsolated {
    let delegate = App()
    NSApplication.shared.delegate = delegate
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.run()
}
