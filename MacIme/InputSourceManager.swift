import AppKit
import Carbon
import os

enum InputLanguage {
    case korean
    case english
}

/// TIS(Text Input Source) API로 현재 입력 소스를 읽고 한/영을 전환한다.
@MainActor
final class InputSourceManager {
    /// 입력 소스가 (어떤 방법으로든) 바뀌면 시스템이 보내는 분산 알림
    static let changedNotification = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)

    private static let koreanInputMethodID = "com.apple.inputmethod.Korean"
    private let logger = Logger(subsystem: "com.local.MacIme", category: "InputSource")
    /// 전환할 때마다 증가. 예약된 재시도가 그 사이의 새 전환을 덮어쓰지 않게 한다
    private var toggleCount = 0

    var currentLanguage: InputLanguage {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return .english }
        return Self.isKorean(source) ? .korean : .english
    }

    /// 전환에 성공하면 true
    @discardableResult
    func toggle() -> Bool {
        let previous = currentLanguage
        guard let target = previous == .korean ? englishSource() : koreanSource() else { return false }
        toggleCount += 1

        if SystemShortcut.postPreviousInputSource() {
            selectIfUnchanged(target, from: previous, toggle: toggleCount)
            return true
        }
        logger.notice("Shortcut unavailable; selecting directly")
        return select(target)
    }

    /// 시스템 단축키를 보냈는데도 언어가 그대로면 직접 선택한다.
    /// 너무 일찍 확인하면 뒤늦게 적용된 단축키가 직접 선택한 것을 다시 뒤집으므로 넉넉히 기다린다.
    private func selectIfUnchanged(_ target: TISInputSource, from previous: InputLanguage, toggle: Int) {
        Task {
            let start = ContinuousClock.now
            while ContinuousClock.now - start < .seconds(1) {
                try? await Task.sleep(nanoseconds: 10_000_000)
                guard toggle == toggleCount else {
                    logger.notice("Toggle superseded before the shortcut took effect")
                    return
                }
                if currentLanguage != previous {
                    logger.notice("Switched by system shortcut in \(String(describing: ContinuousClock.now - start), privacy: .public)")
                    return
                }
            }
            logger.notice("System shortcut did not switch within 1s; selecting directly")
            _ = select(target)
        }
    }

    /// TIS API 로 직접 선택. 앞에 있는 앱이 반응하지 않을 때가 있어 시스템 단축키를 못 쓸 때만 사용한다
    private func select(_ target: TISInputSource) -> Bool {
        guard TISSelectInputSource(target) == noErr else { return false }
        if Self.id(target)?.hasPrefix(Self.koreanInputMethodID) == true {
            ensureKoreanInputMethodStarted(toggle: toggleCount, attemptsLeft: 2)
        }
        return true
    }

    // MARK: - 부팅 후 첫 전환 보정

    /// 부팅 후 첫 한국어 전환은 시스템 선택만 바뀌고 앞에 있는 앱에는 전달되지 않을 때가 있다.
    /// 이때는 한국어 입력기 프로세스가 뜨지 않으므로, 잠시 뒤에도 없으면 영어로 되돌렸다가 다시 선택한다.
    /// 입력기가 한 번 뜬 뒤에는 아무 일도 하지 않는다.
    private func ensureKoreanInputMethodStarted(toggle: Int, attemptsLeft: Int) {
        guard attemptsLeft > 0, !isKoreanInputMethodRunning else { return }
        Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard toggle == toggleCount, currentLanguage == .korean, !isKoreanInputMethodRunning,
                  let english = englishSource(), let korean = koreanSource() else { return }

            logger.notice("Korean input method not running after switch; reselecting (attempts left: \(attemptsLeft))")
            TISSelectInputSource(english)
            try? await Task.sleep(nanoseconds: 50_000_000)
            guard toggle == toggleCount else { return }
            TISSelectInputSource(korean)
            ensureKoreanInputMethodStarted(toggle: toggle, attemptsLeft: attemptsLeft - 1)
        }
    }

    private var isKoreanInputMethodRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.koreanInputMethodID).isEmpty
    }

    // MARK: - 입력 소스 찾기

    private func selectableKeyboardSources() -> [TISInputSource] {
        let filter: [String: Any] = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
            kTISPropertyInputSourceIsSelectCapable as String: true,
            kTISPropertyInputSourceIsEnabled as String: true,
        ]
        guard let list = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() else { return [] }
        return (list as? [TISInputSource]) ?? []
    }

    private func koreanSource() -> TISInputSource? {
        let korean = selectableKeyboardSources().filter(Self.isKorean)
        return korean.first { Self.id($0)?.hasPrefix(Self.koreanInputMethodID) == true } ?? korean.first
    }

    private func englishSource() -> TISInputSource? {
        let layouts = selectableKeyboardSources().filter {
            !Self.isKorean($0) && Self.string($0, kTISPropertyInputSourceType) == (kTISTypeKeyboardLayout as String)
        }
        for preferred in ["com.apple.keylayout.ABC", "com.apple.keylayout.US"] {
            if let match = layouts.first(where: { Self.id($0) == preferred }) { return match }
        }
        return layouts.first
    }

    // MARK: - 속성 읽기

    private static func isKorean(_ source: TISInputSource) -> Bool {
        languages(source).first == "ko"
    }

    private static func id(_ source: TISInputSource) -> String? {
        string(source, kTISPropertyInputSourceID)
    }

    private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let ptr = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }

    private static func languages(_ source: TISInputSource) -> [String] {
        guard let ptr = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return [] }
        return (Unmanaged<CFArray>.fromOpaque(ptr).takeUnretainedValue() as? [String]) ?? []
    }
}
