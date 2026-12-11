import AppKit

/// 둥근 테두리 박스 안에 KO / EN 을 그린 템플릿 이미지 (라이트/다크 모드 자동 대응)
enum StatusIcon {
    private static var cache: [String: NSImage] = [:]

    @MainActor
    static func image(for language: InputLanguage) -> NSImage {
        let text = language == .korean ? "KO" : "EN"
        if let cached = cache[text] { return cached }

        let font = NSFont.systemFont(ofSize: 10, weight: .bold)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let size = NSSize(width: 24, height: 16)

        let image = NSImage(size: size, flipped: false) { rect in
            let box = NSBezierPath(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), xRadius: 3.5, yRadius: 3.5)
            box.lineWidth = 1.5
            NSColor.black.setStroke()
            box.stroke()

            let origin = NSPoint(
                x: (rect.width - textSize.width) / 2,
                y: (rect.height - textSize.height) / 2
            )
            (text as NSString).draw(at: origin, withAttributes: attributes)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = language == .korean ? "한국어 입력" : "영어 입력"
        cache[text] = image
        return image
    }
}
