import Foundation
import Observation
import RacoonCore

@MainActor
@Observable
final class AppController {
    let settings = AppSettingsStore()
    private let hudManager = EdgeHUDManager()
    private var coordinator: SliderCoordinator?

    var permissions = PermissionsManager.currentStatus()
    var multitouchStarted = false
    var eventTapStarted = false
    var visualizerSnapshot = VisualizerSnapshot(touches: [], visualState: .idle, activeEdge: nil)

    init() {
        let coord = SliderCoordinator(
            configuration: settings.configuration,
            onHUDUpdate: { [weak self] update in
                Task { @MainActor [weak self] in
                    self?.hudManager.update(with: update)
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

    func startServices() {
        refreshPermissions()
        guard let coordinator else { return }
        let result = coordinator.start()
        multitouchStarted = result.multitouchStarted
        eventTapStarted = result.eventTapStarted
    }

    func refreshPermissions() {
        permissions = PermissionsManager.currentStatus()
        if permissions.accessibilityGranted && !eventTapStarted {
            eventTapStarted = coordinator?.retryEventTapIfNeeded() ?? false
        }
        if !multitouchStarted, let result = coordinator?.start() {
            multitouchStarted = result.multitouchStarted
            eventTapStarted = result.eventTapStarted || eventTapStarted
        }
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
