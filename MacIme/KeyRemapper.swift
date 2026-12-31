import AppKit
import IOKit
import IOKit.hidsystem

/// FC660MBT 키보드에서만 오른쪽 Option을 오른쪽 Command로 바꾼다.
/// 매핑은 연결이 끊기거나 재부팅하면 사라지므로, 키보드가 연결될 때마다 다시 건다.
@MainActor
final class KeyRemapper {
    private let vendorID = 2652
    private let productID = 34050
    /// 같은 VID/PID를 쓰는 다른 블루투스 키보드가 있을 수 있어 이름까지 확인한다
    private let productName = "FC660MBT"

    private let sourceKey: UInt64 = 0x7_0000_00E6 // 오른쪽 Option
    private let targetKey: UInt64 = 0x7_0000_00E7 // 오른쪽 Command

    private let mappingProperty = "UserKeyMapping" as CFString
    private let sourceField = "HIDKeyboardModifierMappingSrc"
    private let targetField = "HIDKeyboardModifierMappingDst"
    private let disabledKey = "fc660mbtRemapDisabled"
    private var notificationPort: IONotificationPortRef?
    private var iterator: io_iterator_t = 0

    var isEnabled: Bool { !UserDefaults.standard.bool(forKey: disabledKey) }

    func start() {
        guard notificationPort == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notificationPort = port
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .commonModes)

        let matching = IOServiceMatching("IOHIDEventService") as NSMutableDictionary
        matching["IOPropertyMatch"] = ["VendorID": vendorID, "ProductID": productID]
        let result = IOServiceAddMatchingNotification(
            port, kIOFirstMatchNotification, matching, keyboardConnectedCallback,
            Unmanaged.passUnretained(self).toOpaque(), &iterator
        )
        if result != KERN_SUCCESS {
            NSLog("키보드 연결 감지 실패: \(result)")
        }
        // 이터레이터를 비워야 다음 연결부터 알림이 온다
        keyboardConnected(iterator)
    }

    func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(!enabled, forKey: disabledKey)
        applyMapping(enabled: enabled)
    }

    fileprivate func keyboardConnected(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 {
            IOObjectRelease(service)
        }
        // 연결 직후에는 이벤트 시스템에 키보드가 아직 없을 수 있어 몇 번 더 시도한다
        for delay in [0.0, 1.0, 3.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.isEnabled else { return }
                    self.applyMapping(enabled: true)
                }
            }
        }
    }

    /// 이 키의 매핑만 넣거나 빼고, 같은 키보드에 걸린 다른 매핑은 그대로 둔다
    private func applyMapping(enabled: Bool) {
        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []

        for service in services where isTarget(service) {
            let current = IOHIDServiceClientCopyProperty(service, mappingProperty) as? [[String: NSNumber]] ?? []
            var updated = current.filter { $0[sourceField]?.uint64Value != sourceKey }
            if enabled {
                updated.append([
                    sourceField: NSNumber(value: sourceKey),
                    targetField: NSNumber(value: targetKey),
                ])
            }
            guard updated != current else { continue }
            if !IOHIDServiceClientSetProperty(service, mappingProperty, updated as CFArray) {
                NSLog("\(productName) 키 매핑 변경 실패")
            }
        }
    }

    private func isTarget(_ service: IOHIDServiceClient) -> Bool {
        func property(_ key: String) -> Any? { IOHIDServiceClientCopyProperty(service, key as CFString) }
        return property("VendorID") as? Int == vendorID
            && property("ProductID") as? Int == productID
            && property("Product") as? String == productName
    }
}

private func keyboardConnectedCallback(refcon: UnsafeMutableRawPointer?, iterator: io_iterator_t) {
    guard let refcon else { return }
    let remapper = Unmanaged<KeyRemapper>.fromOpaque(refcon).takeUnretainedValue()
    // 알림 포트는 메인 런루프에 붙어 있으므로 항상 메인 스레드에서 호출된다
    MainActor.assumeIsolated {
        remapper.keyboardConnected(iterator)
    }
}
