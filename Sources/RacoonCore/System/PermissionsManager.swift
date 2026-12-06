import AppKit
import ApplicationServices
import Foundation
import IOKit.hid

public struct PermissionStatus: Sendable, Equatable {
    public let accessibilityGranted: Bool
    public let inputMonitoringGranted: Bool

    public init(accessibilityGranted: Bool, inputMonitoringGranted: Bool) {
        self.accessibilityGranted = accessibilityGranted
        self.inputMonitoringGranted = inputMonitoringGranted
    }

    public var allGranted: Bool {
        accessibilityGranted && inputMonitoringGranted
    }
}

public enum PermissionsManager {
    public static func currentStatus() -> PermissionStatus {
        let axGranted = AXIsProcessTrusted()
        let imAccess = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        return PermissionStatus(
            accessibilityGranted: axGranted,
            inputMonitoringGranted: imAccess == kIOHIDAccessTypeGranted
        )
    }

    @MainActor
    public static func requestAccessibilityPrompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    @MainActor
    public static func requestInputMonitoring() {
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    @MainActor
    public static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @MainActor
    public static func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }
}
