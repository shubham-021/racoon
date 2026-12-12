import AppKit
import Foundation
import Observation
import RacoonCore

enum AppResources {
    static func image(named name: String, ext: String = "png") -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: ext),
           let img = NSImage(contentsOf: url) {
            return img
        }
        if let url = Bundle.module.url(forResource: name, withExtension: ext),
           let img = NSImage(contentsOf: url) {
            return img
        }
        return nil
    }
}

@MainActor
@Observable
final class AppController {
    static let shared = AppController()

    let settings = AppSettingsStore()
    private let hudManager = EdgeHUDManager()
    private var coordinator: SliderCoordinator?
    private var settingsWindowController: SettingsWindowController?

    var permissions = PermissionsManager.currentStatus()
    var multitouchStarted = false
    var eventTapStarted = false
    var promptedInputMonitoringSettings = false
    var visualizerSnapshot = VisualizerSnapshot(touches: [], visualState: .idle, activeEdge: nil)

    init() {
        if Bundle.main.bundleURL.pathExtension != "app",
           let appIcon = AppResources.image(named: "AppIcon") {
            NSApplication.shared.applicationIconImage = appIcon
        }

        let coord = SliderCoordinator(
            configuration: settings.configuration,
            onHUDUpdate: { [weak self] update in
                Task { @MainActor [weak self] in
                    self?.hudManager.update(with: update)
                }
            },
            onCornerHUDUpdate: { [weak self] update in
                Task { @MainActor [weak self] in
                    self?.hudManager.showCorner(update)
                }
            },
            onVisualizerUpdate: { [weak self] snapshot in
                Task { @MainActor [weak self] in
                    self?.visualizerSnapshot = snapshot
                }
            }
        )
        self.coordinator = coord
        settings.onConfigurationChanged = { [weak coord] newConfig in
            coord?.updateConfiguration(newConfig)
        }
        startServices()
    }

    func openSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(appController: self)
        }
        settingsWindowController?.show()
    }

    func startServices() {
        permissions = PermissionsManager.currentStatus()
        guard let coordinator else { return }
        let result = coordinator.start(
            startMultitouch: permissions.inputMonitoringGranted,
            startEventTap: permissions.accessibilityGranted
        )
        multitouchStarted = result.multitouchStarted
        eventTapStarted = result.eventTapStarted
    }

    func refreshPermissions() {
        let previouslyGrantedIM = permissions.inputMonitoringGranted
        permissions = PermissionsManager.currentStatus()
        guard let coordinator else { return }

        if permissions.accessibilityGranted && !eventTapStarted {
            eventTapStarted = coordinator.retryEventTapIfNeeded()
        }
        if permissions.inputMonitoringGranted {
            if !multitouchStarted {
                let result = coordinator.start(
                    startMultitouch: true,
                    startEventTap: permissions.accessibilityGranted
                )
                multitouchStarted = result.multitouchStarted
                eventTapStarted = result.eventTapStarted || eventTapStarted
            } else if !previouslyGrantedIM {
                multitouchStarted = coordinator.restartMultitouch()
            }
        }
    }

    func relaunchApp() {
        let bundleURL = Bundle.main.bundleURL
        guard bundleURL.pathExtension == "app" else { return }

        coordinator?.stop()
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = "i=0; while kill -0 \(pid) 2>/dev/null && [ $i -lt 40 ]; do sleep 0.05; i=$((i+1)); done; /usr/bin/open \"$1\""
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "racoon-relaunch", bundleURL.path]
        try? process.run()
        NSApplication.shared.terminate(nil)
    }

    func setVisualizerActive(_ active: Bool) {
        coordinator?.setVisualizerActive(active)
        if !active {
            visualizerSnapshot = VisualizerSnapshot(touches: [], visualState: .idle, activeEdge: nil)
        }
    }

    func toggleGlobalEnabled() {
        settings.configuration.isGloballyEnabled.toggle()
    }
}
