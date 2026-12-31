import AppKit
import PenpoinkCore
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let configFile = Config.standardFile
    private let overlay = InkOverlay()
    private let hotkeys = HotkeyCenter()
    private let hud = HUD()
    private lazy var watcher = FileWatcher { [weak self] in self?.reloadConfig() }
    private var statusItem: NSStatusItem?
    private let toggleItem = NSMenuItem(title: "", action: #selector(toggleOverlay), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "ログイン時に起動", action: #selector(toggleLoginItem), keyEquivalent: "")

    func applicationDidFinishLaunching(_: Notification) {
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSApp.terminate(nil)
            return
        }
        setUpStatusItem()
        overlay.onChange = { [weak self] in self?.updateIcon() }
        do {
            try Config.createIfMissing(at: configFile)
        } catch {
            hud.showError("設定ファイルを作れません: \(error.localizedDescription)")
        }
        apply(Config())
        reloadConfig()
    }

    // MARK: - 設定

    /// 間違いがあれば知らせ、それまでの設定を使い続ける。
    private func reloadConfig() {
        // リンク先が変わることがあるので、読み直すたびに指定する
        watcher.watch([configFile])
        do {
            let config = try Config.read(from: configFile) ?? Config()
            if config != overlay.config { apply(config) }
        } catch {
            hud.showError("設定ファイルを読み込めません: \(error.localizedDescription)")
        }
    }

    private func apply(_ config: Config) {
        overlay.config = config
        hotkeys.unregisterAll()
        if let hotkey = config.hotkey, !hotkeys.register(hotkey, handler: { [weak self] in self?.overlay.toggle() }) {
            hud.showError("ショートカット \(hotkey.symbol) を登録できません")
        }
    }

    // MARK: - メニューバー

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        toggleItem.target = self
        menu.addItem(toggleItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "設定ファイルを開く", action: #selector(openConfig), keyEquivalent: "").target = self
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Penpoink を終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        item.menu = menu
        statusItem = item
        updateIcon()
    }

    /// 書き込みモードの間は塗りつぶしたアイコンにする。
    private func updateIcon() {
        let image = SnoutIcon.image(isFilled: overlay.isActive)
        image.accessibilityDescription = overlay.isActive ? "Penpoink（書き込み中）" : "Penpoink"
        statusItem?.button?.image = image
    }

    func menuWillOpen(_: NSMenu) {
        let shortcut = overlay.config.hotkey.map { "（\($0.symbol)）" } ?? ""
        toggleItem.title = (overlay.isActive ? "消して終える" : "書き始める") + shortcut
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggleOverlay() { overlay.toggle() }

    @objc private func openConfig() {
        // .toml に関連付けたアプリがなければ、テキストエディットで開く
        if NSWorkspace.shared.open(configFile) { return }
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([configFile], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
    }

    @objc private func toggleLoginItem() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            hud.showError("ログイン項目を変更できません: \(error.localizedDescription)")
        }
    }
}
