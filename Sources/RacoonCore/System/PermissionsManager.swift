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

public enum PermissionRequestOutcome: Sendable, Equatable {
    case alreadyGranted
    case systemPromptShown
    case openedSystemSettings
}

public enum PermissionsManager {
    @MainActor
    private static var hasPromptedAccessibility = false
    @MainActor
    private static var hasPromptedInputMonitoring = false

    public static func currentStatus() -> PermissionStatus {
        let axGranted = AXIsProcessTrusted()
        let imAccess = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        return PermissionStatus(
            accessibilityGranted: axGranted,
            inputMonitoringGranted: imAccess == kIOHIDAccessTypeGranted
        )
    }

    @MainActor
    @discardableResult
    public static func requestAccessibilityPrompt() -> PermissionRequestOutcome {
        if AXIsProcessTrusted() {
            return .alreadyGranted
        }

        if !hasPromptedAccessibility {
            hasPromptedAccessibility = true
            // Use the literal key because C header declares kAXTrustedCheckOptionPrompt as non-const var under Swift 6.
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            if AXIsProcessTrustedWithOptions(options) {
                return .alreadyGranted
            }
            return .systemPromptShown
        }

        openAccessibilitySettings()
        return .openedSystemSettings
    }

    @MainActor
    @discardableResult
    public static func requestInputMonitoring() -> PermissionRequestOutcome {
        switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
        case kIOHIDAccessTypeGranted:
            return .alreadyGranted
        case kIOHIDAccessTypeUnknown where !hasPromptedInputMonitoring:
            hasPromptedInputMonitoring = true
            if IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) {
                return .alreadyGranted
            }
            return .systemPromptShown
        default:
            // macOS silently suppresses IOHIDRequestAccess when status is already denied
            // (for example, stale TCC entries from earlier ad-hoc builds); jump directly to Settings.
            openInputMonitoringSettings()
            return .openedSystemSettings
        }
    }

    @MainActor
    public static func openAccessibilitySettings() {
        openPrivacyPane(anchor: "Privacy_Accessibility")
    }

    @MainActor
    public static func openInputMonitoringSettings() {
        openPrivacyPane(anchor: "Privacy_ListenEvent")
    }

    @MainActor
    private static func openPrivacyPane(anchor: String) {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)",
            "x-apple.systempreferences:com.apple.preference.security?\(anchor)"
        ]
        for raw in candidates {
            if let url = URL(string: raw), NSWorkspace.shared.open(url) {
                return
            }
        }
    }
}
