import AppKit
import RacoonCore
import SwiftUI

@MainActor
final class RacoonAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = AppController.shared
        if !controller.permissions.allGranted || !controller.multitouchStarted || !controller.eventTapStarted {
            controller.openSettings()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppController.shared.openSettings()
        return true
    }
}

@main
struct RacoonApp: App {
    @NSApplicationDelegateAdaptor(RacoonAppDelegate.self) private var appDelegate
    @State private var appController = AppController.shared

    private static let activeMenuBarImage: NSImage? = makeMenuBarNSImage(alpha: 1.0)
    private static let pausedMenuBarImage: NSImage? = makeMenuBarNSImage(alpha: 0.45)

    var body: some Scene {
        MenuBarExtra {
            menuContent
        } label: {
            menuBarIcon
        }
        .menuBarExtraStyle(.menu)
    }

    @ViewBuilder
    private var menuBarIcon: some View {
        let enabled = appController.settings.configuration.isGloballyEnabled
        if let nsImage = enabled ? Self.activeMenuBarImage : Self.pausedMenuBarImage {
            Image(nsImage: nsImage)
                .renderingMode(.original)
        } else {
            Image(systemName: enabled ? "hand.draw.fill" : "hand.draw")
        }
    }

    private static func makeMenuBarNSImage(alpha: CGFloat) -> NSImage? {
        guard let source = AppResources.image(named: "MenuBarIcon") else { return nil }
        let targetSize = NSSize(width: 18, height: 18)
        let image = NSImage(size: targetSize, flipped: false) { rect in
            source.draw(in: rect, from: .zero, operation: .sourceOver, fraction: alpha)
            return true
        }
        image.isTemplate = false
        return image
    }

    @ViewBuilder
    private var menuContent: some View {
        Text(statusHeader)
            .font(.caption)

        if !appController.permissions.allGranted || !appController.multitouchStarted || !appController.eventTapStarted {
            Button("Finish Permissions Setup...") {
                appController.openSettings()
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

        let activeCorners = TrackpadCorner.allCases.filter { appController.settings.binding(for: $0).isActive }
        if !activeCorners.isEmpty {
            Divider()
            ForEach(activeCorners) { corner in
                let binding = appController.settings.binding(for: corner)
                Text("\(corner.displayName) Corner: \(binding.summaryLabel)")
            }
        }

        Divider()

        Button("Settings & Trackpad Visualizer...") {
            appController.openSettings()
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
}
