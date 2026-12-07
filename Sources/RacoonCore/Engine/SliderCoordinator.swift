import Foundation
import os

public struct HUDUpdate: Sendable, Equatable {
    public let edge: EdgeSide
    public let action: SliderAction
    public let level: Double?
    public let isVisible: Bool

    public init(edge: EdgeSide, action: SliderAction, level: Double?, isVisible: Bool) {
        self.edge = edge
        self.action = action
        self.level = level
        self.isVisible = isVisible
    }
}

public struct CornerHUDUpdate: Sendable, Equatable {
    public let corner: TrackpadCorner
    public let title: String
    public let symbolName: String

    public init(corner: TrackpadCorner, title: String, symbolName: String) {
        self.corner = corner
        self.title = title
        self.symbolName = symbolName
    }
}

public struct VisualizerSnapshot: Sendable, Equatable {
    public let touches: [TouchSample]
    public let visualState: EngineVisualState
    public let activeEdge: EdgeSide?
    public let activeCorner: TrackpadCorner?

    public init(
        touches: [TouchSample],
        visualState: EngineVisualState,
        activeEdge: EdgeSide?,
        activeCorner: TrackpadCorner? = nil
    ) {
        self.touches = touches
        self.visualState = visualState
        self.activeEdge = activeEdge
        self.activeCorner = activeCorner
    }
}

public struct CoordinatorStartResult: Sendable {
    public let multitouchStarted: Bool
    public let eventTapStarted: Bool
}

public final class SliderCoordinator: @unchecked Sendable {
    private struct EngineState {
        var config: AppConfiguration
        var stateMachine = EdgeSliderStateMachine()
        var quantizer = DetentQuantizer()
        var activeLevel: Double?
        var scrollDetentAccumulator: Double = 0
        var latestDeviceID: UInt64 = 0
        var isMultitouchStarted = false
        var publishVisualizer = false
    }

    private let lock: OSAllocatedUnfairLock<EngineState>
    private let multitouch = MultitouchBridge()
    private let haptics = HapticEngine()
    private lazy var cursorFreezer = CursorFreezer(
        onPanicUnlock: { [weak self] in
            self?.handlePanicUnlock()
        },
        onCornerTriggered: { [weak self] corner in
            self?.handleCornerTriggered(corner)
        }
    )

    private let volumeController = AudioVolumeController()
    private let displayController = DisplayBrightnessController()
    private let keyboardController = KeyboardBrightnessController()
    private let nightShiftController = NightShiftController()
    private let scrollZoomController = ScrollZoomController()
    private lazy var cornerExecutor = CornerActionExecutor(volumeController: volumeController)

    private let onHUDUpdate: @Sendable (HUDUpdate) -> Void
    private let onCornerHUDUpdate: (@Sendable (CornerHUDUpdate) -> Void)?
    private let onVisualizerUpdate: @Sendable (VisualizerSnapshot) -> Void

    public init(
        configuration: AppConfiguration,
        onHUDUpdate: @escaping @Sendable (HUDUpdate) -> Void,
        onCornerHUDUpdate: (@Sendable (CornerHUDUpdate) -> Void)? = nil,
        onVisualizerUpdate: @escaping @Sendable (VisualizerSnapshot) -> Void
    ) {
        self.lock = OSAllocatedUnfairLock(initialState: EngineState(config: configuration))
        self.onHUDUpdate = onHUDUpdate
        self.onCornerHUDUpdate = onCornerHUDUpdate
        self.onVisualizerUpdate = onVisualizerUpdate
    }

    deinit {
        stop()
    }

    @discardableResult
    public func start(startMultitouch: Bool = true, startEventTap: Bool = true) -> CoordinatorStartResult {
        let mtAlreadyRunning = lock.withLock { $0.isMultitouchStarted }
        let mtOK: Bool
        if mtAlreadyRunning {
            mtOK = true
        } else if startMultitouch {
            mtOK = multitouch.start { [weak self] deviceID, samples in
                self?.handleTouchFrame(deviceID: deviceID, samples: samples)
            }
            lock.withLock { $0.isMultitouchStarted = mtOK }
        } else {
            mtOK = false
        }

        let tapOK = startEventTap ? cursorFreezer.start() : cursorFreezer.isRunning
        return CoordinatorStartResult(multitouchStarted: mtOK, eventTapStarted: tapOK)
    }

    @discardableResult
    public func restartMultitouch() -> Bool {
        multitouch.stop()
        let mtOK = multitouch.start { [weak self] deviceID, samples in
            self?.handleTouchFrame(deviceID: deviceID, samples: samples)
        }
        lock.withLock { $0.isMultitouchStarted = mtOK }
        return mtOK
    }

    public func stop() {
        lock.withLock {
            $0.isMultitouchStarted = false
            _ = $0.stateMachine.reset()
        }
        cursorFreezer.stop()
        multitouch.stop()
    }

    public func updateConfiguration(_ config: AppConfiguration) {
        lock.withLock { $0.config = config }
    }

    public func setVisualizerActive(_ active: Bool) {
        lock.withLock { $0.publishVisualizer = active }
    }

    public func retryEventTapIfNeeded() -> Bool {
        cursorFreezer.start()
    }

    private func handlePanicUnlock() {
        let resetOutput = lock.withLock { state -> EdgeFrameOutput in
            state.activeLevel = nil
            state.scrollDetentAccumulator = 0
            return state.stateMachine.reset()
        }
        onVisualizerUpdate(VisualizerSnapshot(touches: [], visualState: resetOutput.visualState, activeEdge: nil))
    }

    private func handleCornerTriggered(_ corner: TrackpadCorner) {
        let (binding, enabled, hudEnabled, deviceID) = lock.withLock { state -> (CornerBinding, Bool, Bool, UInt64) in
            (
                state.config.binding(for: corner),
                state.config.isGloballyEnabled,
                state.config.hudEnabled,
                state.latestDeviceID
            )
        }
        guard enabled, binding.isActive else { return }

        if binding.hapticsEnabled {
            haptics.play(.tick, deviceID: deviceID)
        }
        cornerExecutor.execute(binding)
        if hudEnabled {
            onCornerHUDUpdate?(
                CornerHUDUpdate(
                    corner: corner,
                    title: binding.summaryLabel,
                    symbolName: binding.actionKind.symbolName
                )
            )
        }
    }

    private func handleTouchFrame(deviceID: UInt64, samples: [TouchSample]) {
        let now = ProcessInfo.processInfo.systemUptime
        let lastKey = cursorFreezer.lastKeyEventTime
        let precision = cursorFreezer.isPrecisionModifierActive

        let (output, shouldPublishVis) = lock.withLock { state -> (EdgeFrameOutput, Bool) in
            state.latestDeviceID = deviceID
            let out = state.stateMachine.process(
                touches: samples,
                config: state.config,
                now: now,
                lastKeyEventTime: lastKey,
                isPrecisionModifierActive: precision
            )
            return (out, state.publishVisualizer)
        }

        cursorFreezer.setArmedCorner(output.armedCorner)
        cursorFreezer.setFrozen(output.shouldFreezeCursor, now: now)
        if output.shouldFreezeCursor {
            cursorFreezer.refreshActiveTouch(now: now)
        }

        for event in output.events {
            processSliderEvent(event, deviceID: deviceID)
        }

        if shouldPublishVis {
            onVisualizerUpdate(
                VisualizerSnapshot(
                    touches: samples.filter { $0.phase.isActiveContact },
                    visualState: output.visualState,
                    activeEdge: output.activeEdge,
                    activeCorner: output.armedCorner
                )
            )
        }
    }

    private func processSliderEvent(_ event: EdgeSliderEvent, deviceID: UInt64) {
        switch event {
        case let .engaged(edge, action):
            let current = readCurrentLevel(for: action)
            lock.withLock { state in
                state.activeLevel = current
                state.scrollDetentAccumulator = 0
                state.quantizer.reset(initialLevel: current, steps: action.detentStepCount)
            }
            if action == .zoom {
                scrollZoomController.resetZoomAccumulator()
            }
            if shouldShowHUD(), action != .none {
                onHUDUpdate(HUDUpdate(edge: edge, action: action, level: current, isVisible: true))
            }

        case let .delta(edge, action, normalizedDelta, hapticsEnabled):
            switch action {
            case .none:
                break
            case .keyboardBrightness, .displayBrightness, .systemVolume, .nightShift:
                let (newLevel, hapticEvent): (Double, DetentQuantizer.Event?) = lock.withLock { state in
                    let base = state.activeLevel ?? readCurrentLevel(for: action) ?? 0.5
                    let updated = min(max(base + normalizedDelta, 0.0), 1.0)
                    state.activeLevel = updated
                    let haptic = hapticsEnabled ? state.quantizer.update(level: updated, steps: action.detentStepCount) : nil
                    return (updated, haptic)
                }

                writeLevel(Float(newLevel), for: action)
                if let hapticEvent {
                    haptics.play(hapticEvent == .endStop ? .endStop : .tick, deviceID: deviceID)
                }
                if shouldShowHUD() {
                    onHUDUpdate(HUDUpdate(edge: edge, action: action, level: newLevel, isVisible: true))
                }

            case .smoothScroll:
                scrollZoomController.applyScrollDelta(normalizedDelta, vertical: edge.isVertical)
                if hapticsEnabled {
                    let shouldTick = lock.withLock { state -> Bool in
                        state.scrollDetentAccumulator += abs(normalizedDelta)
                        if state.scrollDetentAccumulator >= 0.045 {
                            state.scrollDetentAccumulator = 0
                            return true
                        }
                        return false
                    }
                    if shouldTick {
                        haptics.play(.tick, deviceID: deviceID)
                    }
                }

            case .zoom:
                let stepped = scrollZoomController.applyZoomDelta(normalizedDelta)
                if stepped && hapticsEnabled {
                    haptics.play(.tick, deviceID: deviceID)
                }
            }

        case let .released(edge, action):
            let finalLevel = lock.withLock { state -> Double? in
                let val = state.activeLevel
                state.activeLevel = nil
                state.scrollDetentAccumulator = 0
                return val
            }
            if shouldShowHUD(), action != .none {
                onHUDUpdate(HUDUpdate(edge: edge, action: action, level: finalLevel, isVisible: false))
            }
        }
    }

    private func shouldShowHUD() -> Bool {
        lock.withLock { $0.config.hudEnabled }
    }

    private func readCurrentLevel(for action: SliderAction) -> Double? {
        switch action {
        case .systemVolume:
            volumeController.currentLevel.map(Double.init)
        case .displayBrightness:
            displayController.currentLevel.map(Double.init)
        case .keyboardBrightness:
            keyboardController.currentLevel.map(Double.init)
        case .nightShift:
            nightShiftController.currentLevel.map(Double.init)
        case .none, .smoothScroll, .zoom:
            nil
        }
    }

    private func writeLevel(_ level: Float, for action: SliderAction) {
        switch action {
        case .systemVolume:
            volumeController.setLevel(level)
        case .displayBrightness:
            displayController.setLevel(level)
        case .keyboardBrightness:
            keyboardController.setLevel(level)
        case .nightShift:
            nightShiftController.setLevel(level)
        case .none, .smoothScroll, .zoom:
            break
        }
    }
}
