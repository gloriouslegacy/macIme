import CoreGraphics
import Foundation

/// 시스템 설정의 '이전 입력 소스 선택' 단축키(기본 Ctrl+Space)를 대신 눌러 준다.
/// TISSelectInputSource 와 달리 macOS 가 직접 전환하므로 앞에 있는 앱에도 전달된다.
/// '손쉬운 사용' 권한이 필요하다.
enum SystemShortcut {
    private static let previousInputSourceKey = "60"

    static var hasPermission: Bool { CGPreflightPostEventAccess() }

    static func requestPermission() {
        CGRequestPostEventAccess()
    }

    /// 수정키와 그 왼쪽 키 코드
    private static let modifierKeys: [(flag: CGEventFlags, keyCode: CGKeyCode)] = [
        (.maskControl, 59), (.maskAlternate, 58), (.maskShift, 56), (.maskCommand, 55),
    ]

    /// 단축키를 보냈으면 true. 권한이 없거나 단축키가 꺼져 있으면 아무것도 보내지 않고 false.
    ///
    /// 수정키를 누르고 떼는 이벤트까지 실제 키보드와 같은 순서로 보낸다. 본 키만 보내면 시스템이
    /// 수정키를 계속 누르고 있는 것으로 보고 입력 소스 전환을 늦게 확정한다.
    static func postPreviousInputSource() -> Bool {
        guard hasPermission, let shortcut = previousInputSourceShortcut() else { return false }
        let modifiers = modifierKeys.filter { shortcut.flags.contains($0.flag) }

        var events: [CGEvent?] = []
        func add(_ keyCode: CGKeyCode, down: Bool, flags: CGEventFlags) {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: down)
            event?.flags = flags
            events.append(event)
        }

        var held: CGEventFlags = []
        for modifier in modifiers {
            held.insert(modifier.flag)
            add(modifier.keyCode, down: true, flags: held)
        }
        add(shortcut.keyCode, down: true, flags: shortcut.flags)
        add(shortcut.keyCode, down: false, flags: shortcut.flags)
        for modifier in modifiers.reversed() {
            held.remove(modifier.flag)
            add(modifier.keyCode, down: false, flags: held)
        }

        // 수정키가 눌린 채로 남지 않도록 모두 만들어졌을 때만 보낸다
        let ready = events.compactMap { $0 }
        guard ready.count == events.count else { return false }
        ready.forEach { $0.post(tap: .cghidEventTap) }
        return true
    }

    /// 켜져 있다고 확인된 경우에만 반환한다. (꺼진 단축키를 보내면 앱에 Ctrl+Space 가 입력된다)
    static func previousInputSourceShortcut() -> (keyCode: CGKeyCode, flags: CGEventFlags)? {
        let domain = "com.apple.symbolichotkeys" as CFString
        CFPreferencesAppSynchronize(domain)
        guard let all = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, domain) as? [String: Any],
              let entry = all[previousInputSourceKey] as? [String: Any],
              (entry["enabled"] as? NSNumber)?.boolValue == true,
              let value = entry["value"] as? [String: Any],
              let parameters = value["parameters"] as? [NSNumber], parameters.count == 3,
              let keyCode = CGKeyCode(exactly: parameters[1].intValue)
        else { return nil }
        return (keyCode, CGEventFlags(rawValue: parameters[2].uint64Value))
    }
}
