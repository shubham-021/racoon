import AppKit
import RacoonCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Bindable var settings: AppSettingsStore
    let appController: AppController
    let onSaveAndDone: () -> Void

    @State private var selectedEdge: EdgeSide = .right
    @State private var selectedCorner: TrackpadCorner = .bottomRight
    @State private var selectedTab: SettingsTab = .edges
    @State private var availableShortcuts: [String] = []
    @State private var testStatusMessage: String?
    @State private var testSucceeded: Bool?
    @State private var isTestingAction = false

    private let testExecutor = CornerActionExecutor()

    enum SettingsTab: String, CaseIterable {
        case edges = "Edge Sliders"
        case corners = "Corner Clicks"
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
            case .corners:
                cornersTab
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
                mode: .edges,
                selectedEdge: $selectedEdge,
                selectedCorner: $selectedCorner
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

    private var cornersTab: some View {
        VStack(spacing: 16) {
            TrackpadVisualizerView(
                configuration: settings.configuration,
                snapshot: appController.visualizerSnapshot,
                mode: .corners,
                selectedEdge: $selectedEdge,
                selectedCorner: $selectedCorner
            )

            Picker("Corner", selection: $selectedCorner) {
                ForEach(TrackpadCorner.allCases) { corner in
                    Text(corner.displayName).tag(corner)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: selectedCorner) { _, _ in
                testStatusMessage = nil
                testSucceeded = nil
            }

            cornerEditorForm(for: selectedCorner)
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

    private func cornerEditorForm(for corner: TrackpadCorner) -> some View {
        let binding = Binding<CornerBinding>(
            get: { settings.binding(for: corner) },
            set: { settings.configuration.corners[corner] = $0 }
        )
        let current = binding.wrappedValue

        return Form {
            Toggle("Enable \(corner.displayName) Corner Click", isOn: binding.isEnabled)

            Picker("Action", selection: binding.actionKind) {
                ForEach(CornerActionKind.allCases) { kind in
                    Label(kind.displayName, systemImage: kind.symbolName).tag(kind)
                }
            }
            .onChange(of: current.actionKind) { _, _ in
                testStatusMessage = nil
                testSucceeded = nil
            }

            if current.isEnabled && current.actionKind != .none {
                cornerActionConfigSection(binding: binding, current: current)

                HStack {
                    Text("Corner Size")
                    Slider(value: binding.zoneSizePercent, in: 0.06...0.24, step: 0.01)
                    Text("\(Int((current.zoneSizePercent * 100).rounded()))%")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }

                Toggle("Haptic Click Feedback", isOn: binding.hapticsEnabled)

                HStack {
                    Button {
                        runCornerTest(current)
                    } label: {
                        if isTestingAction {
                            Text("Running...")
                        } else {
                            Label("Test Action", systemImage: "play.fill")
                        }
                    }
                    .disabled(!current.isActive || isTestingAction)

                    if let testStatusMessage {
                        Text(testStatusMessage)
                            .font(.caption)
                            .foregroundStyle((testSucceeded ?? true) ? .green : .red)
                            .lineLimit(2)
                    } else {
                        Spacer()
                        Text("Click this corner physically on the trackpad to trigger.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task {
            if availableShortcuts.isEmpty {
                availableShortcuts = await CornerActionExecutor.listAppleShortcuts()
            }
        }
    }

    @ViewBuilder
    private func cornerActionConfigSection(
        binding: Binding<CornerBinding>,
        current: CornerBinding
    ) -> some View {
        switch current.actionKind {
        case .none:
            EmptyView()

        case .runCommand:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TextField("Command (runs via /bin/zsh -lc)", text: binding.command)
                        .font(.system(.body, design: .monospaced))
                    Button("Script...") {
                        if let path = chooseFile(allowApplications: false) {
                            let escaped = "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
                            binding.command.wrappedValue = escaped
                        }
                    }
                }
                Text("Example: open -a Terminal or osascript -e 'display notification \"Hi\"'")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

        case .openApplication:
            HStack(spacing: 10) {
                if !current.applicationPath.isEmpty {
                    let icon = NSWorkspace.shared.icon(forFile: current.applicationPath)
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 22, height: 22)
                    Text(FileManager.default.displayName(atPath: current.applicationPath))
                        .fontWeight(.medium)
                    Text(current.applicationPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text("No application chosen")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Choose App...") {
                    if let path = chooseFile(allowApplications: true) {
                        binding.applicationPath.wrappedValue = path
                    }
                }
            }

        case .openURL:
            HStack {
                TextField("URL or file path (https://..., raycast://..., ~/...)", text: binding.urlString)
                Button("File...") {
                    if let path = chooseFile(allowApplications: false) {
                        binding.urlString.wrappedValue = path
                    }
                }
            }

        case .runShortcut:
            HStack {
                TextField("Apple Shortcut name", text: binding.shortcutName)
                if !availableShortcuts.isEmpty {
                    Menu("Pick") {
                        ForEach(availableShortcuts, id: \.self) { name in
                            Button(name) {
                                binding.shortcutName.wrappedValue = name
                            }
                        }
                    }
                }
            }

        case .keyboardShortcut:
            HStack {
                Text("Shortcut")
                Spacer()
                HotkeyRecorderView(hotkey: binding.hotkey)
            }

        case .toggleMute, .playPauseMedia, .missionControl, .sleepDisplay:
            EmptyView()
        }
    }

    private func chooseFile(allowApplications: Bool) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if allowApplications {
            panel.allowedContentTypes = [.application]
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
            panel.message = "Choose an application to open when clicking this corner."
        } else {
            panel.message = "Choose a script or file."
        }
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    private func runCornerTest(_ binding: CornerBinding) {
        isTestingAction = true
        testStatusMessage = nil
        testSucceeded = nil
        Task {
            let result = await testExecutor.testExecute(binding)
            testSucceeded = result.succeeded
            testStatusMessage = result.message
            isTestingAction = false
        }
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
