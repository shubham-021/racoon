import AppKit
import RacoonCore
import SwiftUI

final class EdgeHUDPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 52, height: 210),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        ignoresMouseEvents = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class EdgeHUDManager {
    private var panel: EdgeHUDPanel?
    private var dismissTask: Task<Void, Never>?

    func update(with update: HUDUpdate) {
        dismissTask?.cancel()

        if !update.isVisible {
            dismissTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(850))
                guard !Task.isCancelled else { return }
                self?.hide()
            }
            return
        }

        let panel = ensurePanel()
        let isVertical = update.edge.isVertical
        let size = isVertical ? NSSize(width: 56, height: 220) : NSSize(width: 240, height: 56)

        let view = EdgeHUDView(
            edge: update.edge,
            action: update.action,
            level: update.level
        )
        panel.contentView = NSHostingView(rootView: view)
        panel.setFrame(frame(for: update.edge, size: size), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    func showCorner(_ update: CornerHUDUpdate) {
        dismissTask?.cancel()

        let panel = ensurePanel()
        let size = NSSize(width: 224, height: 48)
        panel.contentView = NSHostingView(rootView: CornerHUDView(update: update))
        panel.setFrame(frame(for: update.corner, size: size), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func ensurePanel() -> EdgeHUDPanel {
        if let panel { return panel }
        let created = EdgeHUDPanel()
        self.panel = created
        return created
    }

    private func frame(for edge: EdgeSide, size: NSSize) -> NSRect {
        let screenFrame = NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let inset: CGFloat = 18

        let origin: NSPoint
        switch edge {
        case .right:
            origin = NSPoint(
                x: screenFrame.maxX - size.width - inset,
                y: screenFrame.midY - size.height / 2
            )
        case .left:
            origin = NSPoint(
                x: screenFrame.minX + inset,
                y: screenFrame.midY - size.height / 2
            )
        case .top:
            origin = NSPoint(
                x: screenFrame.midX - size.width / 2,
                y: screenFrame.maxY - size.height - inset
            )
        case .bottom:
            origin = NSPoint(
                x: screenFrame.midX - size.width / 2,
                y: screenFrame.minY + inset
            )
        }

        return NSRect(origin: origin, size: size)
    }

    private func frame(for corner: TrackpadCorner, size: NSSize) -> NSRect {
        let screenFrame = NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let inset: CGFloat = 18

        let origin: NSPoint
        switch corner {
        case .topLeft:
            origin = NSPoint(x: screenFrame.minX + inset, y: screenFrame.maxY - size.height - inset)
        case .topRight:
            origin = NSPoint(x: screenFrame.maxX - size.width - inset, y: screenFrame.maxY - size.height - inset)
        case .bottomLeft:
            origin = NSPoint(x: screenFrame.minX + inset, y: screenFrame.minY + inset)
        case .bottomRight:
            origin = NSPoint(x: screenFrame.maxX - size.width - inset, y: screenFrame.minY + inset)
        }

        return NSRect(origin: origin, size: size)
    }
}
