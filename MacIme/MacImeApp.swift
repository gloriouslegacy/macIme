import AppKit

@main
struct MacImeApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // Dock 아이콘 없이 메뉴막대에만 표시
        app.run()
    }
}
