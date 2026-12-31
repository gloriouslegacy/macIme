import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let inputSources = InputSourceManager()
    private let monitor = RightCommandMonitor()
    private let keyRemapper = KeyRemapper()
    private let updater = Updater()
    private var statusItem: NSStatusItem!
    private var keyRemapMenuItem: NSMenuItem!
    private var loginItemMenuItem: NSMenuItem!
    private var installUpdateMenuItem: NSMenuItem!
    private var installUpdateSeparator: NSMenuItem!
    private var checkUpdateMenuItem: NSMenuItem!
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
        keyRemapper.start()
        configureLoginItemOnFirstLaunch()

        updater.onChange = { [weak self] in self?.updateUpdateMenuItems() }
        updater.startAutomaticChecks()
    }

    // MARK: - 메뉴막대

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        let menu = NSMenu()
        menu.delegate = self

        installUpdateMenuItem = NSMenuItem(title: "", action: #selector(installUpdate), keyEquivalent: "")
        installUpdateMenuItem.target = self
        menu.addItem(installUpdateMenuItem)
        installUpdateSeparator = .separator()
        menu.addItem(installUpdateSeparator)

        let toggleItem = NSMenuItem(title: "한영 전환", action: #selector(toggleFromMenu), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        keyRemapMenuItem = NSMenuItem(title: "FC660MBT: 오른쪽 Option을 Command로 사용", action: #selector(toggleKeyRemap), keyEquivalent: "")
        keyRemapMenuItem.target = self
        menu.addItem(keyRemapMenuItem)

        loginItemMenuItem = NSMenuItem(title: "로그인 시 자동 실행", action: #selector(toggleLoginItem), keyEquivalent: "")
        loginItemMenuItem.target = self
        menu.addItem(loginItemMenuItem)

        checkUpdateMenuItem = NSMenuItem(title: "업데이트 확인 (현재 v\(Updater.currentVersion))", action: #selector(checkForUpdates), keyEquivalent: "")
        checkUpdateMenuItem.target = self
        menu.addItem(checkUpdateMenuItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        statusItem.menu = menu
        updateUpdateMenuItems()
    }

    /// 새 버전이 있을 때만 메뉴 맨 위에 '업데이트 설치' 항목을 보인다
    private func updateUpdateMenuItems() {
        let release = updater.available
        installUpdateMenuItem.isHidden = release == nil
        installUpdateSeparator.isHidden = release == nil
        installUpdateMenuItem.isEnabled = !updater.isInstalling
        if let release {
            installUpdateMenuItem.title = updater.isInstalling
                ? "업데이트 설치 중… (v\(release.version))"
                : "업데이트 설치 (v\(release.version))"
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        keyRemapMenuItem.state = keyRemapper.isEnabled ? .on : .off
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
        if RightCommandMonitor.hasPermission, monitor.start() {
            requestShortcutPermissionOnce()
            return
        }

        // 시스템 권한 요청 창을 띄우고, 허용될 때까지 주기적으로 다시 시도
        RightCommandMonitor.requestPermission()
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                if RightCommandMonitor.hasPermission, self.monitor.start() {
                    timer.invalidate()
                    self.permissionTimer = nil
                    self.requestShortcutPermissionOnce()
                }
            }
        }
    }

    /// 시스템 단축키를 보내는 데 필요한 '손쉬운 사용' 권한을 한 번만 요청한다.
    /// 거부하면 입력 소스를 직접 선택하는 방식으로 동작한다.
    private func requestShortcutPermissionOnce() {
        let key = "shortcutPermissionRequested"
        guard !SystemShortcut.hasPermission, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        SystemShortcut.requestPermission()
    }

    // MARK: - FC660MBT 키 변경

    @objc private func toggleKeyRemap() {
        keyRemapper.setEnabled(!keyRemapper.isEnabled)
    }

    // MARK: - 업데이트

    @objc private func checkForUpdates() {
        Task {
            do {
                if let release = try await updater.check() {
                    showAlert("새 버전 v\(release.version)이 있습니다.", "메뉴의 '업데이트 설치'를 눌러 설치하세요.")
                } else {
                    showAlert("최신 버전입니다.", "현재 버전: v\(Updater.currentVersion)")
                }
            } catch {
                showAlert("업데이트를 확인하지 못했습니다.", error.localizedDescription)
            }
        }
    }

    @objc private func installUpdate() {
        Task {
            do {
                try await updater.install()
            } catch {
                showAlert("업데이트를 설치하지 못했습니다.", error.localizedDescription)
            }
        }
    }

    private func showAlert(_ message: String, _ info: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = info
        alert.runModal()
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
