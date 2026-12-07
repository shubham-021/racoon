import AppKit
import CoreGraphics
import Foundation

public struct CornerExecutionResult: Sendable, Equatable {
    public let succeeded: Bool
    public let exitCode: Int32?
    public let message: String

    public init(succeeded: Bool, exitCode: Int32? = nil, message: String) {
        self.succeeded = succeeded
        self.exitCode = exitCode
        self.message = message
    }
}

public final class CornerActionExecutor: @unchecked Sendable {
    private let volumeController: AudioVolumeController

    public init(volumeController: AudioVolumeController = AudioVolumeController()) {
        self.volumeController = volumeController
    }

    public func execute(_ binding: CornerBinding) {
        guard binding.isActive else { return }
        Task.detached(priority: .userInitiated) { [volumeController] in
            _ = await Self.perform(binding, volumeController: volumeController, captureOutput: false)
        }
    }

    public func testExecute(_ binding: CornerBinding) async -> CornerExecutionResult {
        guard binding.isActive else {
            return CornerExecutionResult(succeeded: false, message: "Action is disabled or incomplete.")
        }
        return await Self.perform(binding, volumeController: volumeController, captureOutput: true)
    }

    public static func listAppleShortcuts() async -> [String] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
                process.arguments = ["list"]
                let pipe = Pipe()
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice

                do {
                    try process.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    guard process.terminationStatus == 0,
                          let text = String(data: data, encoding: .utf8) else {
                        continuation.resume(returning: [])
                        return
                    }
                    let names = text
                        .split(whereSeparator: \.isNewline)
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    continuation.resume(returning: names)
                } catch {
                    continuation.resume(returning: [])
                }
            }
        }
    }

    private static func perform(
        _ binding: CornerBinding,
        volumeController: AudioVolumeController,
        captureOutput: Bool
    ) async -> CornerExecutionResult {
        switch binding.actionKind {
        case .none:
            return CornerExecutionResult(succeeded: false, message: "Disabled")

        case .runCommand:
            let command = binding.command.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !command.isEmpty else {
                return CornerExecutionResult(succeeded: false, message: "Empty shell command.")
            }
            return await runProcess(
                executablePath: "/bin/zsh",
                arguments: ["-lc", command],
                captureOutput: captureOutput
            )

        case .openApplication:
            let rawPath = binding.applicationPath.trimmingCharacters(in: .whitespacesAndNewlines)
            let expandedPath = NSString(string: rawPath).expandingTildeInPath
            guard !expandedPath.isEmpty, FileManager.default.fileExists(atPath: expandedPath) else {
                return CornerExecutionResult(succeeded: false, message: "Application not found: \(rawPath)")
            }
            return await openApplication(at: URL(fileURLWithPath: expandedPath))

        case .openURL:
            guard let url = resolveURL(from: binding.urlString) else {
                return CornerExecutionResult(succeeded: false, message: "Invalid URL or file path.")
            }
            let opened = await MainActor.run {
                NSWorkspace.shared.open(url)
            }
            return CornerExecutionResult(
                succeeded: opened,
                message: opened ? "Opened \(url.absoluteString)" : "Could not open \(url.absoluteString)"
            )

        case .runShortcut:
            let name = binding.shortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                return CornerExecutionResult(succeeded: false, message: "Shortcut name is empty.")
            }
            return await runProcess(
                executablePath: "/usr/bin/shortcuts",
                arguments: ["run", name],
                captureOutput: captureOutput
            )

        case .keyboardShortcut:
            guard let hotkey = binding.hotkey else {
                return CornerExecutionResult(succeeded: false, message: "No shortcut recorded.")
            }
            let posted = postKeyboardShortcut(hotkey)
            return CornerExecutionResult(
                succeeded: posted,
                message: posted ? "Sent \(hotkey.displayString)" : "Failed to post keyboard shortcut."
            )

        case .toggleMute:
            let muted = volumeController.toggleMute()
            if let muted {
                return CornerExecutionResult(succeeded: true, message: muted ? "Audio muted" : "Audio unmuted")
            }
            return CornerExecutionResult(succeeded: false, message: "Audio output device does not support mute.")

        case .playPauseMedia:
            let posted = await postMediaPlayPause()
            return CornerExecutionResult(
                succeeded: posted,
                message: posted ? "Toggled media playback" : "Failed to emit media key event."
            )

        case .missionControl:
            let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
            return await openApplication(at: url)

        case .sleepDisplay:
            return await runProcess(
                executablePath: "/usr/bin/pmset",
                arguments: ["displaysleepnow"],
                captureOutput: captureOutput
            )
        }
    }

    private static func resolveURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("/") || trimmed.hasPrefix("~") {
            let expanded = NSString(string: trimmed).expandingTildeInPath
            return URL(fileURLWithPath: expanded)
        }
        if let direct = URL(string: trimmed), direct.scheme != nil {
            return direct
        }
        if trimmed.contains(".") {
            return URL(string: "https://\(trimmed)")
        }
        return nil
    }

    private static func openApplication(at url: URL) async -> CornerExecutionResult {
        do {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
            return CornerExecutionResult(succeeded: true, message: "Opened \(url.deletingPathExtension().lastPathComponent)")
        } catch {
            return CornerExecutionResult(succeeded: false, message: error.localizedDescription)
        }
    }

    private static func runProcess(
        executablePath: String,
        arguments: [String],
        captureOutput: Bool
    ) async -> CornerExecutionResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executablePath)
                process.arguments = arguments
                process.standardInput = FileHandle.nullDevice

                if captureOutput {
                    let stdoutPipe = Pipe()
                    let stderrPipe = Pipe()
                    process.standardOutput = stdoutPipe
                    process.standardError = stderrPipe

                    do {
                        try process.run()
                        let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                        let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                        process.waitUntilExit()

                        let code = process.terminationStatus
                        let outStr = String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        let errStr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        let detail = !errStr.isEmpty ? errStr : outStr
                        let clipped = detail.count > 120 ? String(detail.prefix(120)) + "..." : detail
                        let message = clipped.isEmpty
                            ? "Exited with status \(code)"
                            : "Exit \(code): \(clipped)"
                        continuation.resume(returning: CornerExecutionResult(succeeded: code == 0, exitCode: code, message: message))
                    } catch {
                        continuation.resume(returning: CornerExecutionResult(succeeded: false, message: error.localizedDescription))
                    }
                } else {
                    process.standardOutput = FileHandle.nullDevice
                    process.standardError = FileHandle.nullDevice
                    do {
                        try process.run()
                        continuation.resume(returning: CornerExecutionResult(succeeded: true, message: "Launched"))
                    } catch {
                        continuation.resume(returning: CornerExecutionResult(succeeded: false, message: error.localizedDescription))
                    }
                }
            }
        }
    }

    private static func postKeyboardShortcut(_ hotkey: HotkeyBinding) -> Bool {
        let code = CGKeyCode(hotkey.keyCode)
        guard
            let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
            let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)
        else {
            return false
        }

        let flags = CGEventFlags(rawValue: hotkey.modifiersRaw)
        down.flags = flags
        up.flags = flags
        down.setIntegerValueField(.eventSourceUserData, value: CursorFreezer.syntheticEventTag)
        up.setIntegerValueField(.eventSourceUserData, value: CursorFreezer.syntheticEventTag)

        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
        return true
    }

    @MainActor
    private static func postMediaPlayPause() -> Bool {
        let keyCode = 16 // NX_KEYTYPE_PLAY
        let downData = (keyCode << 16) | (0xa << 8)
        let upData = (keyCode << 16) | (0xb << 8)

        guard
            let downEvent = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: 0xa00),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: downData,
                data2: -1
            )?.cgEvent,
            let upEvent = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: 0xb00),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: upData,
                data2: -1
            )?.cgEvent
        else {
            return false
        }

        downEvent.setIntegerValueField(.eventSourceUserData, value: CursorFreezer.syntheticEventTag)
        upEvent.setIntegerValueField(.eventSourceUserData, value: CursorFreezer.syntheticEventTag)
        downEvent.post(tap: .cgSessionEventTap)
        upEvent.post(tap: .cgSessionEventTap)
        return true
    }
}
