import AppKit
import Security

/// GitHub Releases 의 최신 버전을 확인하고, DMG 를 받아 앱을 교체한다.
/// 새 앱이 지금 실행 중인 앱과 같은 인증서로 서명된 경우에만 설치한다.
@MainActor
final class Updater {
    struct Release {
        let version: String
        let dmgURL: URL
    }

    static let repository = "gloriouslegacy/macIme"
    private static let checkInterval: TimeInterval = 24 * 60 * 60

    private(set) var available: Release?
    private(set) var isInstalling = false
    /// 상태가 바뀌면 호출 (메뉴 갱신용)
    var onChange: (() -> Void)?

    private var timer: Timer?

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// 실행 직후 한 번, 이후 하루 한 번 확인
    func startAutomaticChecks() {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            _ = try? await self?.check()
        }
        timer = Timer.scheduledTimer(withTimeInterval: Self.checkInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in _ = try? await self?.check() }
        }
    }

    /// 새 버전이 있으면 반환
    @discardableResult
    func check() async throws -> Release? {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.server }
        let latest = try JSONDecoder().decode(GitHubRelease.self, from: data)
        let version = latest.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))

        if Self.isVersion(version, newerThan: Self.currentVersion),
           let asset = latest.assets.first(where: { $0.name.hasSuffix(".dmg") }) {
            available = Release(version: version, dmgURL: asset.browser_download_url)
        } else {
            available = nil
        }
        onChange?()
        return available
    }

    /// 받은 DMG 로 앱을 교체하고 다시 실행한다. 성공하면 반환하지 않고 앱이 종료된다.
    func install() async throws {
        guard let release = available, !isInstalling else { return }
        isInstalling = true
        onChange?()
        defer {
            isInstalling = false
            onChange?()
        }

        let fm = FileManager.default
        let appURL = Bundle.main.bundleURL
        let work = fm.temporaryDirectory.appendingPathComponent("MacImeUpdate-\(UUID().uuidString)")
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }

        // 1. 다운로드
        let (downloaded, response) = try await URLSession.shared.download(from: release.dmgURL)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.server }
        let dmg = work.appendingPathComponent("update.dmg")
        try fm.moveItem(at: downloaded, to: dmg)

        // 2. DMG 를 마운트해 앱을 임시 폴더로 복사
        let mount = work.appendingPathComponent("mnt")
        let staged = work.appendingPathComponent(appURL.lastPathComponent)
        try await Self.run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path])
        do {
            let items = try fm.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)
            guard let newApp = items.first(where: { $0.pathExtension == "app" }) else { throw UpdateError.invalidPackage }
            try await Self.run("/usr/bin/ditto", [newApp.path, staged.path])
        } catch {
            try? await Self.run("/usr/bin/hdiutil", ["detach", mount.path, "-force"])
            throw error
        }
        try? await Self.run("/usr/bin/hdiutil", ["detach", mount.path, "-force"])

        // 3. 같은 인증서로 서명됐는지 확인 → 교체 → 재실행
        try Self.verifySameSigner(staged)
        _ = try fm.replaceItemAt(appURL, withItemAt: staged)
        // relaunch 가 앱을 종료시켜 defer 가 실행되지 않으므로 여기서 정리
        try? fm.removeItem(at: work)
        relaunch(appURL)
    }

    // MARK: - 내부

    private func relaunch(_ appURL: URL) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", appURL.path]
        try? process.run()
        NSApp.terminate(nil)
    }

    /// 새 앱이 지금 실행 중인 앱의 서명 요구사항(같은 번들 ID + 같은 인증서)을 만족하는지 검사
    nonisolated private static func verifySameSigner(_ url: URL) throws {
        var selfCode: SecCode?
        var selfStatic: SecStaticCode?
        var requirement: SecRequirement?
        var newStatic: SecStaticCode?

        guard SecCodeCopySelf([], &selfCode) == errSecSuccess, let selfCode,
              SecCodeCopyStaticCode(selfCode, [], &selfStatic) == errSecSuccess, let selfStatic,
              SecCodeCopyDesignatedRequirement(selfStatic, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCreateWithPath(url as CFURL, [], &newStatic) == errSecSuccess, let newStatic
        else { throw UpdateError.signature }

        let flags = SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode))
        guard SecStaticCodeCheckValidity(newStatic, flags, requirement) == errSecSuccess else {
            throw UpdateError.signature
        }
    }

    nonisolated static func isVersion(_ lhs: String, newerThan rhs: String) -> Bool {
        let a = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let b = rhs.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    nonisolated private static func run(_ path: String, _ arguments: [String]) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { finished in
                if finished.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: UpdateError.command((path as NSString).lastPathComponent))
                }
            }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}

enum UpdateError: LocalizedError {
    case server
    case invalidPackage
    case signature
    case command(String)

    var errorDescription: String? {
        switch self {
        case .server: return "GitHub에서 업데이트 정보를 받지 못했습니다."
        case .invalidPackage: return "업데이트 파일에 앱이 없습니다."
        case .signature: return "업데이트 앱의 서명이 현재 앱과 달라 설치하지 않았습니다."
        case .command(let name): return "\(name) 실행에 실패했습니다."
        }
    }
}

private struct GitHubRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let browser_download_url: URL
    }

    let tag_name: String
    let assets: [Asset]
}
