import RacoonCore
import SwiftUI

struct PermissionsView: View {
    let appController: AppController

    @State private var promptedInputMonitoringSettings = false

    private var needsPolling: Bool {
        !appController.permissions.allGranted || !appController.multitouchStarted || !appController.eventTapStarted
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Required macOS Permissions")
                        .font(.headline)
                    Text("macOS requires toggling both permissions in System Settings (apps cannot auto-approve themselves). Updates are detected automatically.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Refresh") {
                    appController.refreshPermissions()
                }
            }

            permissionRow(
                title: "Input Monitoring",
                subtitle: "Reads raw built-in MacBook trackpad touch coordinates.",
                granted: appController.permissions.inputMonitoringGranted && appController.multitouchStarted,
                requestAction: {
                    promptedInputMonitoringSettings = true
                    PermissionsManager.requestInputMonitoring()
                },
                openSettingsAction: {
                    promptedInputMonitoringSettings = true
                    PermissionsManager.openInputMonitoringSettings()
                }
            )

            permissionRow(
                title: "Accessibility",
                subtitle: "Freezes cursor movement during edge slides and monitors typing cooldown.",
                granted: appController.permissions.accessibilityGranted && appController.eventTapStarted,
                requestAction: {
                    PermissionsManager.requestAccessibilityPrompt()
                },
                openSettingsAction: {
                    PermissionsManager.openAccessibilitySettings()
                }
            )

            if !appController.permissions.inputMonitoringGranted &&
                promptedInputMonitoringSettings &&
                Bundle.main.bundleURL.pathExtension == "app" {
                HStack(spacing: 12) {
                    Text("Already enabled Input Monitoring in System Settings? macOS often requires restarting the app for it to take effect (or toggling an older ad-hoc entry off and on).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Relaunch Racoon") {
                        appController.relaunchApp()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.top, 2)
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .task(id: needsPolling) {
            guard needsPolling else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { break }
                appController.refreshPermissions()
            }
        }
    }

    private func permissionRow(
        title: String,
        subtitle: String,
        granted: Bool,
        requestAction: @escaping () -> Void,
        openSettingsAction: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(granted ? .green : .orange)
                .font(.title3)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if !granted {
                Button("Request") {
                    requestAction()
                }
                Button("Open Settings") {
                    openSettingsAction()
                }
            } else {
                Text("Granted")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
            }
        }
    }
}
