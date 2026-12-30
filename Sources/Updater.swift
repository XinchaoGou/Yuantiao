import AppKit

final class Updater {
    unowned let owner: Gaze
    let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    var automatic: Bool {
        get { owner.defaults.object(forKey: "autoUpdates") as? Bool ?? true }
        set { owner.defaults.set(newValue, forKey: "autoUpdates") }
    }
    private var progress: String? { didSet { refresh() } }
    private var available: Release?
    init(owner: Gaze) { self.owner = owner }

    func refresh() {
        owner.buttons[4].title = progress ?? available.map { "更新到 \($0.version)…" } ?? "检查更新…  ·  v\(current)"
        owner.buttons[4].isEnabled = progress == nil
        owner.buttons[5].title = "自动检查更新  ·  " + (automatic ? "开" : "关")
    }

    func start() {
        if automatic { check(manual: false) }
        Timer.scheduledTimer(withTimeInterval: 86400, repeats: true) { [weak self] _ in
            if self?.automatic == true { self?.check(manual: false) }
        }
    }

    func check(manual: Bool) {
        guard progress == nil else { return }
        progress = "正在检查更新…"
        Task { @MainActor in
            defer { progress = nil }
            var installing = false
            do {
                let release: Release
                if manual, let pending = available { release = pending }
                else { release = try await Release.latest() }
                guard release.isNewer(than: current) else {
                    available = nil
                    if manual { _ = alert("已是最新版本", "当前版本为远眺 \(current)。") }
                    return
                }
                available = release
                if !manual && (!automatic || owner.resting || owner.sleeping || owner.choosing) { return }
                guard !owner.resting else { return }
                let notes = String((release.body ?? "").prefix(800))
                guard alert("发现远眺 \(release.version)", "当前版本 \(current)\n\n" + notes, action: "下载更新") else { return }
                installing = true
                progress = "正在下载并验证…"
                let app = try await release.download()
                defer { try? FileManager.default.removeItem(at: app.deletingLastPathComponent()) }
                guard !owner.resting, !owner.sleeping, !owner.choosing,
                      alert("更新已验证", "安装远眺 \(release.version) 后将自动重启，保留现有设置。", action: "安装并重启") else { return }
                try Installer.install(app, over: Bundle.main.bundleURL)
                NSApp.terminate(nil)
            } catch {
                available = nil
                if (manual || installing) && !owner.resting && !owner.choosing {
                    _ = alert("更新未完成", error.localizedDescription)
                }
            }
        }
    }

    private func alert(_ title: String, _ text: String, action: String? = nil) -> Bool {
        owner.hideMenu()
        owner.rememberApp()
        owner.choosing = true
        defer {
            owner.choosing = false
            owner.lastApp?.activate(options: [])
        }
        NSApp.activate()
        let panel = NSAlert()
        panel.messageText = title
        panel.informativeText = text
        panel.addButton(withTitle: action ?? "好")
        if action != nil { panel.addButton(withTitle: "稍后") }
        return panel.runModal() == .alertFirstButtonReturn
    }
}
