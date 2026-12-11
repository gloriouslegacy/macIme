import CoreGraphics
import Foundation

/// 오른쪽 Command 키를 "단독으로 눌렀다 뗀 경우"만 감지한다.
/// 오른쪽 Cmd를 누른 채 다른 키·수정키·마우스를 쓰면 일반 Command 조합으로 보고 무시한다.
/// 이벤트를 가로채지 않는 listen-only 탭이라 '입력 모니터링' 권한만 있으면 된다.
@MainActor
final class RightCommandMonitor {
    var onTap: (() -> Void)?

    private let rightCommandKeyCode: Int64 = 54
    private let rightCommandDeviceMask: UInt64 = 0x10 // NX_DEVICERCMDKEYMASK
    private let leftCommandDeviceMask: UInt64 = 0x08 // NX_DEVICELCMDKEYMASK
    /// 이보다 오래 누르고 있다가 떼면 전환하지 않는다
    private let maxTapDuration: TimeInterval = 0.5

    private var tap: CFMachPort?
    private var isDown = false
    private var interrupted = false
    private var downTime: TimeInterval = 0

    static var hasPermission: Bool { CGPreflightListenEventAccess() }

    static func requestPermission() {
        CGRequestListenEventAccess()
    }

    var isRunning: Bool { tap != nil }

    /// 이벤트 탭을 만든다. 권한이 없으면 false.
    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }

        let types: [CGEventType] = [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: rightCommandTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        return true
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // 시스템이 탭을 꺼버린 경우 다시 켠다
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            isDown = false

        case .flagsChanged:
            let flags = event.flags.rawValue
            guard event.getIntegerValueField(.keyboardEventKeycode) == rightCommandKeyCode else {
                if isDown { interrupted = true } // 오른쪽 Cmd를 누른 채 다른 수정키 사용
                return
            }
            let pressed = flags & rightCommandDeviceMask != 0
            if pressed, !isDown {
                isDown = true
                downTime = ProcessInfo.processInfo.systemUptime
                // 이미 다른 수정키를 누른 상태에서 시작했다면 단독 입력이 아님
                let others = CGEventFlags.maskShift.rawValue | CGEventFlags.maskControl.rawValue
                    | CGEventFlags.maskAlternate.rawValue | leftCommandDeviceMask
                interrupted = flags & others != 0
            } else if !pressed, isDown {
                isDown = false
                let held = ProcessInfo.processInfo.systemUptime - downTime
                if !interrupted, held <= maxTapDuration {
                    onTap?()
                }
            }

        default:
            if isDown { interrupted = true }
        }
    }
}

private func rightCommandTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if let refcon {
        let monitor = Unmanaged<RightCommandMonitor>.fromOpaque(refcon).takeUnretainedValue()
        // 탭은 메인 런루프에 붙어 있으므로 항상 메인 스레드에서 호출된다
        MainActor.assumeIsolated {
            monitor.handle(type: type, event: event)
        }
    }
    return Unmanaged.passUnretained(event)
}
