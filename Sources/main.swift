import AppKit
import Carbon.HIToolbox

final class Shade: NSPanel {
    override var canBecomeKey: Bool { true }
    weak var gaze: Gaze?
    override func cancelOperation(_ sender: Any?) { gaze?.skip() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == kVK_Escape { gaze?.skip() }
        else { super.keyDown(with: event) }
    }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, event.clickCount == 2,
           let view = contentView, let hit = view.hitTest(event.locationInWindow),
           !(hit is NSButton) {
            gaze?.skip()
            return
        }
        super.sendEvent(event)
    }

    func dismiss() {
        ignoresMouseEvents = true
        gaze = nil
        orderOut(nil)
        close()
    }

    let countdown = NSTextField(labelWithString: "")
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    init(frame: NSRect, owner: Gaze) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        gaze = owner
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        canHide = false
        isMovable = false
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hasShadow = false
        isOpaque = false
        backgroundColor = NSColor(srgbRed: 0.012, green: 0.045, blue: 0.052, alpha: owner.opacity)
        animationBehavior = .none
        appearance = NSAppearance(named: .darkAqua)
        setFrame(frame, display: false)
        let view = contentView!
        let center = NSView(frame: NSRect(x: view.bounds.midX - 160, y: view.bounds.midY - 105, width: 320, height: 210))
        center.autoresizingMask = [.minXMargin, .maxXMargin, .minYMargin, .maxYMargin]
        view.addSubview(center)
        let mint = NSColor(srgbRed: 0.61, green: 0.89, blue: 0.81, alpha: 1)
        let prompt = NSTextField(labelWithString: "望向 6 米外，放松双眼")
        prompt.font = .systemFont(ofSize: 23, weight: .medium)
        prompt.textColor = .white
        prompt.frame = NSRect(x: 0, y: 162, width: 320, height: 36)
        countdown.font = .monospacedDigitSystemFont(ofSize: 54, weight: .medium)
        countdown.textColor = mint
        countdown.frame = NSRect(x: 0, y: 72, width: 320, height: 75)
        for label in [prompt, countdown] {
            label.alignment = .center
            center.addSubview(label)
        }
        for (title, action, x) in [("5 分钟后提醒", #selector(Gaze.later), 26), ("跳过  Esc", #selector(Gaze.skip), 174)] {
            let button = NSButton(title: title, target: owner, action: action)
            button.isBordered = false
            button.focusRingType = .none
            button.attributedTitle = NSAttributedString(string: title, attributes: [
                .foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 15, weight: .medium)
            ])
            button.frame = NSRect(x: x, y: 10, width: 120, height: 34)
            center.addSubview(button)
        }
    }
}

final class Gaze: NSObject, NSApplicationDelegate {
    lazy var updater = Updater(owner: self)
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let popup = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 302, height: 434),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var outsideClick: Any?
    var lastApp: NSRunningApplication?
    var buttons: [NSButton] = []
    let defaults = UserDefaults.standard
    let workspace = NSWorkspace.shared
    var allowed: [String:String] = [:]
    var interval = 1200
    var remaining = 1200
    var resting = false
    var sleeping = false
    var last = ProcessInfo.processInfo.systemUptime
    var shades: [Shade] = []

    var timer: Timer?

    let display = NSTextField(labelWithString: "")
    let caption = NSTextField(labelWithString: "")
    let details = NSTextField(wrappingLabelWithString: "")

    private let opacityLabel = NSTextField(labelWithString: "遮挡程度")
    private let opacityValue = NSTextField(labelWithString: "")
    let opacitySlider = NSSlider(value: 88, minValue: 0, maxValue: 100, target: nil, action: nil)
    var opacity: CGFloat { CGFloat(opacitySlider.doubleValue.rounded()) / 100 }

    @objc func changeOpacity(_ sender: NSSlider) {
        defaults.set(Int(sender.doubleValue.rounded()), forKey: "shadePercent")
        updateOpacity()
    }

    func updateOpacity() {
        opacityValue.stringValue = "\(Int(opacitySlider.doubleValue.rounded()))%"
    }

    private var keyHandler: EventHandlerRef?
    private(set) var escapeKey: EventHotKeyRef?
    func enableEscape() {
        if keyHandler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                     eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
                guard let context, let event else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                    id.signature == 0x47617A65, id.id == 1 else { return OSStatus(eventNotHandledErr) }
                let owner = Unmanaged<Gaze>.fromOpaque(context).takeUnretainedValue()
                owner.skip()
                return noErr
            }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &keyHandler)
        }
        guard keyHandler != nil, escapeKey == nil else { return }
        let id = EventHotKeyID(signature: 0x47617A65, id: 1)
        RegisterEventHotKey(UInt32(kVK_Escape), 0, id, GetApplicationEventTarget(), 0, &escapeKey)
    }

    func configureHeader() {
        let card = NSView(frame: NSRect(x: 0, y: 0, width: 302, height: 128))
        let icon = NSImageView(frame: NSRect(x: 18, y: 58, width: 52, height: 52))
        icon.image = NSApp.applicationIconImage
        card.addSubview(icon)
        caption.frame = NSRect(x: 82, y: 91, width: 202, height: 19)
        caption.font = .systemFont(ofSize: 13, weight: .medium)
        caption.textColor = .secondaryLabelColor
        display.frame = NSRect(x: 81, y: 51, width: 202, height: 40)
        display.font = .monospacedDigitSystemFont(ofSize: 30, weight: .semibold)
        details.frame = NSRect(x: 20, y: 6, width: 262, height: 40)
        details.font = .systemFont(ofSize: 13)
        details.maximumNumberOfLines = 2
        details.lineBreakMode = .byTruncatingTail
        details.textColor = .secondaryLabelColor
        for label in [caption, display, details] { card.addSubview(label) }
        popup.isReleasedWhenClosed = false
        popup.level = .popUpMenu
        popup.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        popup.isOpaque = false
        popup.backgroundColor = .clear
        popup.hasShadow = true
        let background = NSVisualEffectView(frame: popup.contentView!.bounds)
        background.material = .popover
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true
        popup.contentView = background
        card.frame.origin.y = 296
        background.addSubview(card)
        for (index, action) in [#selector(breakAction), #selector(skipNext), #selector(intervalList(_:)), #selector(appList(_:)), #selector(checkUpdate), #selector(autoUpdate), #selector(quit)].enumerated() {
            let button = NSButton(title: "", target: self, action: action)
            button.frame = NSRect(x: 17, y: 205 - index * 32, width: 268, height: 29)
            button.bezelStyle = .rounded
            button.focusRingType = .none
            background.addSubview(button)
            buttons.append(button)
        }
        opacityLabel.frame = NSRect(x: 21, y: 268, width: 140, height: 20)
        opacityValue.frame = NSRect(x: 204, y: 268, width: 77, height: 20)
        opacityValue.alignment = .right
        opacityValue.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        opacitySlider.frame = NSRect(x: 19, y: 241, width: 264, height: 24)
        opacitySlider.setAccessibilityLabel("遮挡程度")
        opacitySlider.target = self
        opacitySlider.action = #selector(changeOpacity(_:))
        opacitySlider.isContinuous = true
        opacitySlider.doubleValue = defaults.object(forKey: "shadePercent") as? Double ?? 88
        updateOpacity()
        background.addSubview(opacityLabel)
        background.addSubview(opacityValue)
        background.addSubview(opacitySlider)
        buttons[6].title = "退出远眺"
        updater.refresh()
    }

    @objc func checkUpdate() {
        hideMenu()
        updater.check(manual: true)
    }

    @objc func autoUpdate() {
        updater.automatic.toggle()
        updater.refresh()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMenu()
        return true
    }

    @objc func rememberApp() {
        if let app = workspace.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastApp = app
        }
    }

    var choosing = false
    func applicationDidBecomeActive(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, NSApp.isActive, !self.choosing else { return }
            self.restoreFocus()
        }
    }

    func restoreFocus() {
        if let previous = lastApp, !previous.isTerminated { previous.activate(options: []) }
        if NSApp.isActive { NSApp.hide(nil) }
    }

    @objc func hideMenu() {
        popup.orderOut(nil)
        if let monitor = outsideClick { NSEvent.removeMonitor(monitor) }
        outsideClick = nil
    }

    @objc func toggleMenu() {
        if popup.isVisible { hideMenu() } else { showMenu() }
    }

    func showMenu() {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.resting, let button = self.status.button, let window = button.window else { return }
            if NSApp.isActive { self.restoreFocus() }
            if NSApp.isHidden { NSApp.unhideWithoutActivation() }
            let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
            let bounds = window.screen?.visibleFrame ?? NSScreen.main!.visibleFrame
            let x = max(bounds.minX + 4, min(anchor.midX - 151, bounds.maxX - 306))
            self.popup.setFrameOrigin(NSPoint(x: x, y: anchor.minY - self.popup.frame.height - 4))
            self.popup.orderFrontRegardless()
            if self.outsideClick == nil {
                self.outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
                    self?.hideMenu()
                }
            }
        }
    }

    @objc func breakAction() {
        hideMenu()
        if resting { skip() } else { startBreak() }
    }
    @objc func quit() { NSApp.terminate(nil) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        allowed = defaults.dictionary(forKey: "allowed") as? [String:String] ?? [:]
        interval = defaults.object(forKey: "interval") as? Int ?? 1200
        remaining = interval
        status.button?.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "远眺")
        status.button?.target = self
        status.button?.action = #selector(toggleMenu)
        rememberApp()
        workspace.notificationCenter.addObserver(self, selector: #selector(rememberApp), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        let center = workspace.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self, selector: #selector(sleepNow), name: name, object: nil)
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(wake), name: name, object: nil)
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(self, selector: #selector(tick), name: name, object: nil)
        }
        timer = Timer(timeInterval: 0.25, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer!, forMode: .common)
        NotificationCenter.default.addObserver(self, selector: #selector(syncScreens),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        center.addObserver(self, selector: #selector(syncScreens),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        configureHeader()
        updater.start()
        refresh()
        if NSApp.isActive { showMenu() }
    }

    @objc func sleepNow() {
        hideMenu()
        sleeping = true
        refresh()
    }
    @objc func wake() {
        sleeping = false
        refresh()
    }
    @objc func refresh() {
        last = ProcessInfo.processInfo.systemUptime
        tick()
    }
    func reset(_ seconds: Int) {
        resting = false
        if let key = escapeKey {
            UnregisterEventHotKey(key)
            escapeKey = nil
        }
        for shade in shades { shade.dismiss() }
        shades.removeAll()
        remaining = seconds
        last = ProcessInfo.processInfo.systemUptime
    }
    var activeExceptions: [String] {
        guard !allowed.isEmpty else { return [] }
        return workspace.runningApplications.compactMap { app in
            app.isTerminated ? nil : allowed[app.bundleIdentifier ?? ""]
        }.sorted()
    }

    @objc func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let active = activeExceptions
        if resting && (sleeping || !active.isEmpty) {
            // A meeting can start after the overlays have already appeared.
            reset(interval)
        } else if sleeping || (choosing && !resting) {
            last = now
        } else if now - last >= 1 {
            let elapsed = Int(now - last)
            last += Double(elapsed)
            remaining -= elapsed
            if remaining <= 0 {
                if resting || !active.isEmpty {
                    reset(interval)
                } else {
                    startBreak()
                }
            }
        }
        let time = String(format: "%02d:%02d", remaining / 60, remaining % 60)
        let title = sleeping ? "休眠" : time
        if status.button?.title != title { status.button?.title = title }

        if sleeping { caption.stringValue = "屏幕休眠" }
        else if resting { caption.stringValue = "休息剩余" }
        else { caption.stringValue = active.isEmpty ? "距离下次休息" : "距离下次检查" }
        display.stringValue = time
        display.textColor = .labelColor
        details.stringValue = active.isEmpty
            ? "每 \(interval / 60) 分钟，望向 6 米外 20 秒"
            : "到点自动跳过 · \(active.joined(separator: "、")) 运行中"
        details.toolTip = details.stringValue
        status.button?.toolTip = caption.stringValue + " " + time + " · " + details.stringValue
        buttons[0].title = resting ? "结束休息" : "立即休息 20 秒"
        buttons[0].isEnabled = !sleeping && active.isEmpty
        buttons[1].title = remaining > interval ? "已跳过下次休息" : "跳过下次休息"
        buttons[1].isEnabled = !sleeping && remaining <= interval
        buttons[2].title = "休息间隔 · \(interval / 60) 分钟  ▾"
        buttons[3].title = "白名单 · \(allowed.count) 个应用  ▾"
        for shade in shades { shade.countdown.stringValue = "\(remaining) 秒" }
    }

    @objc func startBreak() {
        guard !resting, !sleeping else { return }
        guard activeExceptions.isEmpty else { reset(interval); return }
        resting = true
        remaining = 20
        last = ProcessInfo.processInfo.systemUptime
        hideMenu()
        enableEscape()
        syncScreens()
    }

    @objc func syncScreens() {
        guard resting else { return }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        cover(NSScreen.screens.map { $0.frame })
    }

    func cover(_ frames: [NSRect]) {
        var old = shades
        shades = frames.map { frame in
            let shade: Shade
            if let index = old.firstIndex(where: { $0.frame == frame }) {
                shade = old.remove(at: index)
            } else {
                shade = Shade(frame: frame, owner: self)
            }
            shade.countdown.stringValue = "\(remaining) 秒"
            shade.orderFrontRegardless()
            return shade
        }
        for shade in old { shade.dismiss() }
        if escapeKey == nil { shades.first?.makeKey() }
    }
    @objc func later() { guard resting else { return }; reset(300); tick() }
    @objc func skip() { guard resting else { return }; reset(interval); tick() }
    @objc func skipNext() {
        hideMenu()
        guard !sleeping else { return }
        if resting { skip(); return }
        guard remaining <= interval else { return }
        remaining += interval
        tick()
    }
    @objc func change(_ item: NSMenuItem) {
        interval = item.tag * 60
        defaults.set(interval, forKey: "interval")
        reset(interval)
        tick()
    }
    @objc func edit(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        allowed[id] = allowed[id] == nil ? item.title : nil
        defaults.set(allowed, forKey: "allowed")
        refresh()
    }
    @objc func choose() {
        let picker = NSOpenPanel()
        picker.directoryURL = URL(fileURLWithPath: "/Applications")
        picker.allowedContentTypes = [.applicationBundle]
        picker.allowsMultipleSelection = true
        hideMenu()
        rememberApp()
        choosing = true
        defer { choosing = false }
        NSApp.activate(ignoringOtherApps: true)
        defer { lastApp?.activate(options: []) }
        if picker.runModal() == .OK {
            for url in picker.urls {
                if let id = Bundle(url: url)?.bundleIdentifier {
                    allowed[id] = url.deletingPathExtension().lastPathComponent
                }
            }
            defaults.set(allowed, forKey: "allowed")
            refresh()
        }
    }
    @discardableResult
    func add(_ title: String, _ action: Selector?, to list: NSMenu) -> NSMenuItem {
        let item = list.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }
    @objc func intervalList(_ sender: NSButton) {
        let times = NSMenu()
        for minutes in [1, 10, 15, 20, 25, 30, 45, 60] {
            let item = add("\(minutes) 分钟", #selector(change), to: times)
            item.tag = minutes
            item.state = interval == minutes * 60 ? .on : .off
        }
        times.popUp(positioning: nil, at: .zero, in: sender)
    }
    @objc func appList(_ sender: NSButton) {
        let apps = NSMenu()
        add("从访达选择应用…", #selector(choose), to: apps)
        apps.addItem(.separator())
        add("勾选的应用运行时，到点跳过休息", nil, to: apps)
        var names = allowed
        for app in workspace.runningApplications where app.activationPolicy == .regular {
            if let id = app.bundleIdentifier, let name = app.localizedName { names[id] = name }
        }
        for (id,name) in names.sorted(by: { $0.value.localizedStandardCompare($1.value) == .orderedAscending }) {
            let item = add(name, #selector(edit), to: apps)
            item.representedObject = id
            item.state = allowed[id] == nil ? .off : .on
        }
        apps.popUp(positioning: nil, at: .zero, in: sender)
    }
}
let app = NSApplication.shared
let delegate = Gaze()
#if BREAK_TESTS
runBreakTests(delegate)
#else
app.delegate = delegate
app.run()
#endif
