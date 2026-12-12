import AppKit
import CoreGraphics
import Observation
import RacoonCore
import SwiftUI

@MainActor
@Observable
final class HotkeyRecorderModel {
    var isRecording = false
    @ObservationIgnored private var eventMonitor: Any?

    isolated deinit {
        stopRecording()
    }

    func startRecording(onCapture: @escaping @MainActor (HotkeyBinding) -> Void) {
        stopRecording()
        isRecording = true
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                self.stopRecording()
                return nil
            }
            let captured = Self.binding(from: event)
            onCapture(captured)
            self.stopRecording()
            return nil
        }
    }

    func stopRecording() {
        isRecording = false
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    private static func binding(from event: NSEvent) -> HotkeyBinding {
        let relevant = event.modifierFlags.intersection([.command, .option, .control, .shift])
        var cgFlags: CGEventFlags = []
        var prefix = ""

        if relevant.contains(.control) {
            cgFlags.insert(.maskControl)
            prefix += "⌃"
        }
        if relevant.contains(.option) {
            cgFlags.insert(.maskAlternate)
            prefix += "⌥"
        }
        if relevant.contains(.shift) {
            cgFlags.insert(.maskShift)
            prefix += "⇧"
        }
        if relevant.contains(.command) {
            cgFlags.insert(.maskCommand)
            prefix += "⌘"
        }

        let keyLabel = keyDisplayName(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers)
        return HotkeyBinding(
            keyCode: event.keyCode,
            modifiersRaw: cgFlags.rawValue,
            displayString: prefix + keyLabel
        )
    }

    private static func keyDisplayName(keyCode: UInt16, characters: String?) -> String {
        switch keyCode {
        case 36: return "Return"
        case 48: return "Tab"
        case 49: return "Space"
        case 51: return "Delete"
        case 53: return "Esc"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        case 122: return "F1"
        case 120: return "F2"
        case 99: return "F3"
        case 118: return "F4"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 100: return "F8"
        case 101: return "F9"
        case 109: return "F10"
        case 103: return "F11"
        case 111: return "F12"
        default:
            if let chars = characters?.trimmingCharacters(in: .whitespacesAndNewlines), !chars.isEmpty {
                return chars.uppercased()
            }
            return "Key(\(keyCode))"
        }
    }
}

struct HotkeyRecorderView: View {
    @Binding var hotkey: HotkeyBinding?
    let model: HotkeyRecorderModel

    var body: some View {
        HStack(spacing: 8) {
            Button {
                if model.isRecording {
                    model.stopRecording()
                } else {
                    model.startRecording { captured in
                        hotkey = captured
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: model.isRecording ? "record.circle" : "keyboard")
                        .foregroundStyle(model.isRecording ? .red : .secondary)
                    Text(buttonLabel)
                        .monospacedDigit()
                }
                .frame(minWidth: 160)
            }
            .buttonStyle(.bordered)

            if hotkey != nil && !model.isRecording {
                Button("Clear") {
                    hotkey = nil
                }
            }
        }
        .onDisappear {
            model.stopRecording()
        }
    }

    private var buttonLabel: String {
        if model.isRecording {
            return "Press Shortcut (Esc cancels)"
        }
        return hotkey?.displayString ?? "Record Shortcut..."
    }
}
