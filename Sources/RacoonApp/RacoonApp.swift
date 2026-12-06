import AppKit
import RacoonCore
import SwiftUI

@main
struct RacoonApp: App {
    @State private var appController = AppController()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra {
            menuContent
        } label: {
            Image(systemName: appController.settings.configuration.isGloballyEnabled ? "hand.draw.fill" : "hand.draw")
        }
        .menuBarExtraStyle(.menu)

        Window("Racoon Settings", id: "settings") {
            SettingsView(settings: appController.settings, appController: appController)
        }
        .windowResizability(.contentSize)
    }

    @ViewBuilder
    private var menuContent: some View {
        Text(statusHeader)
            .font(.caption)

        if !appController.permissions.allGranted || !appController.multitouchStarted || !appController.eventTapStarted {
            Button("Finish Permissions Setup...") {
                openSettingsWindow()
            }
        }

        Toggle(
            "Enable Edge Sliders",
            isOn: Binding(
                get: { appController.settings.configuration.isGloballyEnabled },
                set: { appController.settings.configuration.isGloballyEnabled = $0 }
            )
        )

        Divider()

        ForEach(EdgeSide.allCases) { side in
            let binding = appController.settings.binding(for: side)
            Text("\(side.displayName): \(binding.isActive ? binding.action.displayName : "Disabled")")
        }

        Divider()

        Button("Settings & Trackpad Visualizer...") {
            openSettingsWindow()
        }
        .keyboardShortcut(",", modifiers: .command)

        Button("Quit Racoon") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }

    private var statusHeader: String {
        if !appController.permissions.allGranted {
            return "Racoon: Permissions Required"
        }
        return appController.settings.configuration.isGloballyEnabled ? "Racoon: Active" : "Racoon: Paused"
    }

    private func openSettingsWindow() {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "settings")
    }
}
