import Carbon
import Foundation

enum InputLanguage {
    case korean
    case english
}

/// TIS(Text Input Source) API로 현재 입력 소스를 읽고 한/영을 전환한다.
@MainActor
final class InputSourceManager {
    /// 입력 소스가 (어떤 방법으로든) 바뀌면 시스템이 보내는 분산 알림
    static let changedNotification = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)

    var currentLanguage: InputLanguage {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return .english }
        return Self.isKorean(source) ? .korean : .english
    }

    /// 전환에 성공하면 true
    @discardableResult
    func toggle() -> Bool {
        let target = currentLanguage == .korean ? englishSource() : koreanSource()
        guard let target else { return false }
        return TISSelectInputSource(target) == noErr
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
        return korean.first { Self.id($0)?.hasPrefix("com.apple.inputmethod.Korean") == true } ?? korean.first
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
