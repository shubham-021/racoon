import RacoonCore
import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettingsStore
    let appController: AppController
    let onSaveAndDone: () -> Void

    @State private var selectedEdge: EdgeSide = .right
    @State private var selectedTab: SettingsTab = .edges

    enum SettingsTab: String, CaseIterable {
        case edges = "Edge Sliders"
        case general = "Safety & General"
    }

    var body: some View {
        VStack(spacing: 16) {
            if !appController.permissions.allGranted || !appController.multitouchStarted || !appController.eventTapStarted {
                PermissionsView(appController: appController)
            }

            HStack(spacing: 12) {
                if let icon = AppResources.image(named: "AppIcon") {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 28, height: 28)
                }

                Text("Racoon")
                    .font(.headline)

                Spacer()

                Picker("", selection: $selectedTab) {
                    ForEach(SettingsTab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 300)
            }

            switch selectedTab {
            case .edges:
                edgesTab
            case .general:
                generalTab
            }

            Divider()

            HStack {
                Button("Reset Defaults") {
                    settings.resetDefaults()
                }

                Spacer()

                Button("Save & Done") {
                    onSaveAndDone()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 680, minHeight: 640)
        .onAppear {
            appController.setVisualizerActive(true)
            appController.refreshPermissions()
        }
        .onDisappear {
            appController.setVisualizerActive(false)
        }
    }

    private var edgesTab: some View {
        VStack(spacing: 16) {
            TrackpadVisualizerView(
                configuration: settings.configuration,
                snapshot: appController.visualizerSnapshot,
                selectedEdge: $selectedEdge
            )

            Picker("Edge", selection: $selectedEdge) {
                ForEach(EdgeSide.allCases) { side in
                    Text(side.displayName).tag(side)
                }
            }
            .pickerStyle(.segmented)

            edgeEditorForm(for: selectedEdge)
        }
    }

    private func edgeEditorForm(for side: EdgeSide) -> some View {
        let binding = Binding<EdgeBinding>(
            get: { settings.binding(for: side) },
            set: { settings.configuration.bindings[side] = $0 }
        )

        return Form {
            Toggle("Enable \(side.displayName)", isOn: binding.isEnabled)

            Picker("Action", selection: binding.action) {
                ForEach(SliderAction.allCases) { action in
                    Label(action.displayName, systemImage: action.symbolName).tag(action)
                }
            }

            if binding.wrappedValue.isEnabled && binding.wrappedValue.action != .none {
                HStack {
                    Text("Edge Width")
                    Slider(value: binding.zoneWidthPercent, in: 0.03...0.22, step: 0.01)
                    Text("\(Int((binding.wrappedValue.zoneWidthPercent * 100).rounded()))%")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }

                HStack {
                    Text("Corner Dead Zone")
                    Slider(value: binding.cornerDeadZonePercent, in: 0.0...0.25, step: 0.01)
                    Text("\(Int((binding.wrappedValue.cornerDeadZonePercent * 100).rounded()))%")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }

                HStack {
                    Text("Sensitivity")
                    Slider(value: binding.sensitivity, in: 0.4...2.5, step: 0.1)
                    Text(String(format: "%.1fx", binding.wrappedValue.sensitivity))
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }

                Toggle("Invert Slide Direction", isOn: binding.invertDirection)
                Toggle("Haptic Detents", isOn: binding.hapticsEnabled)
            }
        }
        .formStyle(.grouped)
    }

    private var generalTab: some View {
        Form {
            Section("Behavior") {
                Toggle("Enable Edge Sliders Globally", isOn: $settings.configuration.isGloballyEnabled)
                Toggle("Freeze Cursor While Sliding", isOn: $settings.configuration.freezeCursorDuringSlide)
                Toggle("Show Edge HUD Pill", isOn: $settings.configuration.hudEnabled)
                Toggle("Hold Shift or Option for 0.25x Precision Mode", isOn: $settings.configuration.precisionModifierEnabled)
            }

            Section("Palm & Typing Protection") {
                HStack {
                    Text("Typing Cooldown")
                    Slider(
                        value: Binding(
                            get: { Double(settings.configuration.typingCooldownMs) },
                            set: { settings.configuration.typingCooldownMs = Int($0.rounded()) }
                        ),
                        in: 0...600,
                        step: 25
                    )
                    Text("\(settings.configuration.typingCooldownMs) ms")
                        .monospacedDigit()
                        .frame(width: 64, alignment: .trailing)
                }

                HStack {
                    Text("Palm Rejection Area Limit")
                    Slider(
                        value: Binding(
                            get: { Double(settings.configuration.palmAreaThreshold) },
                            set: { settings.configuration.palmAreaThreshold = Float($0.rounded()) }
                        ),
                        in: 120...900,
                        step: 20
                    )
                    Text("\(Int(settings.configuration.palmAreaThreshold))")
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                }
            }

            Section("System") {
                Toggle("Launch at Login", isOn: $settings.launchAtLogin)

                HStack {
                    Text("Press Escape anytime to force-unlock cursor freeze.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset Defaults") {
                        settings.resetDefaults()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
