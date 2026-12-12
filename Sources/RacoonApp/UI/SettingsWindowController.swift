import AppKit
import RacoonCore
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let appController: AppController
    private let viewModel = SettingsViewModel()
    private var window: NSWindow?
    private var terminationObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?

    var isVisible: Bool {
        window?.isVisible == true
    }

    init(appController: AppController) {
        self.appController = appController
        super.init()
        installObservers()
    }

    isolated deinit {
        if let terminationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(terminationObserver)
        }
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }
    }

    func show() {
        let win = ensureWindow()
        appController.setVisualizerActive(true)
        appController.refreshPermissions()

        NSApp.setActivationPolicy(.regular)
        if !win.isVisible {
            win.center()
        }
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func saveAndClose() {
        appController.settings.save()
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        viewModel.hotkeyRecorder.stopRecording()
        appController.setVisualizerActive(false)
        NSApp.setActivationPolicy(.accessory)
    }

    private func ensureWindow() -> NSWindow {
        if let window { return window }

        let rootView = SettingsView(
            settings: appController.settings,
            appController: appController,
            viewModel: viewModel,
            onSaveAndDone: { [weak self] in
                self?.saveAndClose()
            }
        )
        let hostingController = NSHostingController(rootView: rootView)
        let win = NSWindow(contentViewController: hostingController)
        win.title = "Racoon Settings"
        win.styleMask = [.titled, .closable, .miniaturizable]
        win.isReleasedWhenClosed = false
        win.hidesOnDeactivate = false
        win.canHide = false
        win.collectionBehavior = [.moveToActiveSpace, .managed, .participatesInCycle]
        win.setContentSize(NSSize(width: 700, height: 640))
        win.delegate = self

        self.window = win
        return win
    }

    private func installObservers() {
        terminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.bundleIdentifier
            Task { @MainActor [weak self] in
                guard let self, self.isVisible else { return }
                if bundleID == "com.apple.systempreferences" {
                    self.appController.refreshPermissions()
                    self.window?.makeKeyAndOrderFront(nil)
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
        }

        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isVisible else { return }
                self.appController.refreshPermissions()
            }
        }
    }
}
