import Foundation

public struct HotkeyBinding: Codable, Equatable, Sendable {
    public var keyCode: UInt16
    public var modifiersRaw: UInt64
    public var displayString: String

    public init(keyCode: UInt16, modifiersRaw: UInt64, displayString: String) {
        self.keyCode = keyCode
        self.modifiersRaw = modifiersRaw
        self.displayString = displayString
    }
}

public enum CornerActionKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case runCommand
    case openApplication
    case openURL
    case runShortcut
    case keyboardShortcut
    case toggleMute
    case playPauseMedia
    case missionControl
    case sleepDisplay

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: "Disabled"
        case .runCommand: "Run Shell Command"
        case .openApplication: "Open Application"
        case .openURL: "Open URL or File"
        case .runShortcut: "Run Apple Shortcut"
        case .keyboardShortcut: "Press Keyboard Shortcut"
        case .toggleMute: "Toggle Audio Mute"
        case .playPauseMedia: "Play / Pause Media"
        case .missionControl: "Mission Control"
        case .sleepDisplay: "Sleep Display"
        }
    }

    public var symbolName: String {
        switch self {
        case .none: "slash.circle"
        case .runCommand: "terminal.fill"
        case .openApplication: "app.badge"
        case .openURL: "link"
        case .runShortcut: "sparkles"
        case .keyboardShortcut: "keyboard"
        case .toggleMute: "speaker.slash.fill"
        case .playPauseMedia: "playpause.fill"
        case .missionControl: "macwindow.on.rectangle"
        case .sleepDisplay: "moon.zzz.fill"
        }
    }
}

public struct CornerBinding: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var actionKind: CornerActionKind
    public var command: String
    public var applicationPath: String
    public var urlString: String
    public var shortcutName: String
    public var hotkey: HotkeyBinding?
    public var zoneSizePercent: Double
    public var hapticsEnabled: Bool

    public init(
        isEnabled: Bool = false,
        actionKind: CornerActionKind = .none,
        command: String = "",
        applicationPath: String = "",
        urlString: String = "",
        shortcutName: String = "",
        hotkey: HotkeyBinding? = nil,
        zoneSizePercent: Double = 0.12,
        hapticsEnabled: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.actionKind = actionKind
        self.command = command
        self.applicationPath = applicationPath
        self.urlString = urlString
        self.shortcutName = shortcutName
        self.hotkey = hotkey
        self.zoneSizePercent = min(max(zoneSizePercent, 0.06), 0.25)
        self.hapticsEnabled = hapticsEnabled
    }

    public var isActive: Bool {
        guard isEnabled else { return false }
        switch actionKind {
        case .none:
            return false
        case .runCommand:
            return !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .openApplication:
            return !applicationPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .openURL:
            return !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .runShortcut:
            return !shortcutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .keyboardShortcut:
            return hotkey != nil
        case .toggleMute, .playPauseMedia, .missionControl, .sleepDisplay:
            return true
        }
    }

    public var summaryLabel: String {
        guard isActive else { return "Disabled" }
        switch actionKind {
        case .none:
            return "Disabled"
        case .runCommand:
            let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.count > 28 ? String(trimmed.prefix(28)) + "..." : trimmed
        case .openApplication:
            return URL(fileURLWithPath: applicationPath).deletingPathExtension().lastPathComponent
        case .openURL:
            let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.count > 28 ? String(trimmed.prefix(28)) + "..." : trimmed
        case .runShortcut:
            return shortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
        case .keyboardShortcut:
            return hotkey?.displayString ?? actionKind.displayName
        case .toggleMute, .playPauseMedia, .missionControl, .sleepDisplay:
            return actionKind.displayName
        }
    }

    enum CodingKeys: String, CodingKey {
        case isEnabled
        case actionKind
        case command
        case applicationPath
        case urlString
        case shortcutName
        case hotkey
        case zoneSizePercent
        case hapticsEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        let actionKind = try container.decodeIfPresent(CornerActionKind.self, forKey: .actionKind) ?? .none
        let command = try container.decodeIfPresent(String.self, forKey: .command) ?? ""
        let applicationPath = try container.decodeIfPresent(String.self, forKey: .applicationPath) ?? ""
        let urlString = try container.decodeIfPresent(String.self, forKey: .urlString) ?? ""
        let shortcutName = try container.decodeIfPresent(String.self, forKey: .shortcutName) ?? ""
        let hotkey = try container.decodeIfPresent(HotkeyBinding.self, forKey: .hotkey)
        let zoneSizePercent = try container.decodeIfPresent(Double.self, forKey: .zoneSizePercent) ?? 0.12
        let hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true

        self.init(
            isEnabled: isEnabled,
            actionKind: actionKind,
            command: command,
            applicationPath: applicationPath,
            urlString: urlString,
            shortcutName: shortcutName,
            hotkey: hotkey,
            zoneSizePercent: zoneSizePercent,
            hapticsEnabled: hapticsEnabled
        )
    }
}
