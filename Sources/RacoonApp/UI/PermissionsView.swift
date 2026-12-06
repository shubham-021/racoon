import RacoonCore
import SwiftUI

struct PermissionsView: View {
    let appController: AppController

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Required macOS Permissions")
                        .font(.headline)
                    Text("Racoon needs Input Monitoring to read trackpad edges and Accessibility to freeze the cursor while sliding.")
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
                    PermissionsManager.requestInputMonitoring()
                },
                openSettingsAction: {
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
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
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
