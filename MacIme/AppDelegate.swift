import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let inputSources = InputSourceManager()
    private let monitor = RightCommandMonitor()
    private var statusItem: NSStatusItem!
    private var loginItemMenuItem: NSMenuItem!
    private var permissionTimer: Timer?

    private let loginItemConfiguredKey = "loginItemConfigured"

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        updateIcon()

        // Caps Lock, 시스템 입력 메뉴 등 다른 경로로 바뀌어도 아이콘을 맞춘다
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(inputSourceDidChange),
            name: InputSourceManager.changedNotification,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )

        monitor.onTap = { [weak self] in self?.toggleInputSource() }
        startMonitoring()
        configureLoginItemOnFirstLaunch()
    }

    // MARK: - 메뉴막대

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        let menu = NSMenu()
        menu.delegate = self

        let toggleItem = NSMenuItem(title: "한영 전환", action: #selector(toggleFromMenu), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        loginItemMenuItem = NSMenuItem(title: "로그인 시 자동 실행", action: #selector(toggleLoginItem), keyEquivalent: "")
        loginItemMenuItem.target = self
        menu.addItem(loginItemMenuItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        loginItemMenuItem.state = LoginItem.isEnabled ? .on : .off
    }

    private func updateIcon() {
        statusItem.button?.image = StatusIcon.image(for: inputSources.currentLanguage)
    }

    @objc private func inputSourceDidChange() {
        updateIcon()
    }

    // MARK: - 한영 전환

    private func toggleInputSource() {
        if !inputSources.toggle() { NSSound.beep() }
        updateIcon()
    }

    @objc private func toggleFromMenu() {
        toggleInputSource()
    }

    // MARK: - 입력 모니터링 권한 / 키 감지

    private func startMonitoring() {
        if RightCommandMonitor.hasPermission, monitor.start() { return }

        // 시스템 권한 요청 창을 띄우고, 허용될 때까지 주기적으로 다시 시도
        RightCommandMonitor.requestPermission()
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                if RightCommandMonitor.hasPermission, self.monitor.start() {
                    timer.invalidate()
                    self.permissionTimer = nil
                }
            }
        }
    }

    // MARK: - 로그인 항목

    private func configureLoginItemOnFirstLaunch() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: loginItemConfiguredKey) else { return }
        defaults.set(true, forKey: loginItemConfiguredKey)
        try? LoginItem.setEnabled(true)
    }

    @objc private func toggleLoginItem() {
        do {
            try LoginItem.setEnabled(!LoginItem.isEnabled)
        } catch {
            NSLog("로그인 항목 변경 실패: \(error.localizedDescription)")
            NSSound.beep()
        }
    }
}
