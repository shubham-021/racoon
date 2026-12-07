import Foundation
import Observation
import ServiceManagement

@MainActor
@Observable
public final class AppSettingsStore {
    private static let defaultsKey = "com.racoon.app.configuration.v1"

    public var configuration: AppConfiguration {
        didSet {
            save()
            onConfigurationChanged?(configuration)
        }
    }

    public var launchAtLogin: Bool {
        didSet {
            updateLaunchAtLogin(launchAtLogin)
        }
    }

    public var onConfigurationChanged: ((AppConfiguration) -> Void)?

    public init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let decoded = try? JSONDecoder().decode(AppConfiguration.self, from: data) {
            self.configuration = decoded
        } else {
            self.configuration = AppConfiguration()
        }
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    public func binding(for side: EdgeSide) -> EdgeBinding {
        configuration.binding(for: side)
    }

    public func binding(for corner: TrackpadCorner) -> CornerBinding {
        configuration.binding(for: corner)
    }

    public func updateBinding(for side: EdgeSide, _ mutate: (inout EdgeBinding) -> Void) {
        var next = configuration.binding(for: side)
        mutate(&next)
        configuration.bindings[side] = next
    }

    public func updateBinding(for corner: TrackpadCorner, _ mutate: (inout CornerBinding) -> Void) {
        var next = configuration.binding(for: corner)
        mutate(&next)
        configuration.corners[corner] = next
    }

    public func resetDefaults() {
        configuration = AppConfiguration()
    }

    public func save() {
        if let data = try? JSONEncoder().encode(configuration) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }
}
