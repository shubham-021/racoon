import CMultitouchShim
import Darwin
import os
import Testing
@testable import RacoonCore

@Suite("Racoon Core Tests")
struct EdgeSliderStateMachineTests {
    @Test("MTTouch C struct size matches 96-byte Apple MultitouchSupport layout")
    func mtTouchStructLayout() {
        #expect(MemoryLayout<MTTouch>.size == 96)
    }

    @Test("Zone classification respects edge bands and corner dead zones")
    func zoneClassification() {
        let config = AppConfiguration()
        #expect(EdgeSliderStateMachine.matchingEdge(forX: 0.96, y: 0.50, config: config) == .right)
        #expect(EdgeSliderStateMachine.matchingEdge(forX: 0.04, y: 0.50, config: config) == .left)
        #expect(EdgeSliderStateMachine.matchingEdge(forX: 0.50, y: 0.96, config: config) == .top)
        #expect(EdgeSliderStateMachine.matchingEdge(forX: 0.50, y: 0.04, config: config) == nil)
        #expect(EdgeSliderStateMachine.matchingEdge(forX: 0.96, y: 0.04, config: config) == nil)
        #expect(EdgeSliderStateMachine.matchingEdge(forX: 0.50, y: 0.50, config: config) == nil)
    }

    @Test("Center touchdown dragging into edge stays ignored")
    func entryOriginLock() {
        let config = AppConfiguration()
        var machine = EdgeSliderStateMachine()

        let frame1 = machine.process(
            touches: [TouchSample(id: 1, x: 0.50, y: 0.50, phase: .making)],
            config: config,
            now: 10.0,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: false
        )
        #expect(frame1.shouldFreezeCursor == false)
        #expect(frame1.visualState == .ignoredCenter)

        let frame2 = machine.process(
            touches: [TouchSample(id: 1, x: 0.97, y: 0.60, phase: .touching)],
            config: config,
            now: 10.02,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: false
        )
        #expect(frame2.shouldFreezeCursor == false)
        #expect(frame2.events.isEmpty)
    }

    @Test("Right edge slide engages, emits scaled deltas, and releases cleanly")
    func rightEdgeEngageAndSlide() {
        let config = AppConfiguration()
        var machine = EdgeSliderStateMachine()

        let down = machine.process(
            touches: [TouchSample(id: 7, x: 0.96, y: 0.40, phase: .making)],
            config: config,
            now: 10.0,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: false
        )
        #expect(down.shouldFreezeCursor == true)
        #expect(down.visualState == .candidate)
        #expect(down.events.isEmpty)

        let slide1 = machine.process(
            touches: [TouchSample(id: 7, x: 0.96, y: 0.45, phase: .touching)],
            config: config,
            now: 10.02,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: false
        )
        #expect(slide1.shouldFreezeCursor == true)
        #expect(slide1.visualState == .engaged)
        #expect(slide1.events.count == 2)
        if case let .delta(edge, action, delta, _) = slide1.events[1] {
            #expect(edge == .right)
            #expect(action == .keyboardBrightness)
            #expect(abs(delta - 0.05) < 0.001)
        } else {
            Issue.record("Expected delta event")
        }

        let precisionSlide = machine.process(
            touches: [TouchSample(id: 7, x: 0.96, y: 0.49, phase: .touching)],
            config: config,
            now: 10.04,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: true
        )
        if case let .delta(_, _, delta, _) = precisionSlide.events.first {
            #expect(abs(delta - 0.01) < 0.001)
        } else {
            Issue.record("Expected precision delta event")
        }

        let release = machine.process(
            touches: [TouchSample(id: 7, x: 0.96, y: 0.49, phase: .leaving)],
            config: config,
            now: 10.06,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: false
        )
        #expect(release.shouldFreezeCursor == false)
        #expect(release.events == [.released(edge: .right, action: .keyboardBrightness)])
    }

    @Test("Top edge horizontal slide supports invert direction and sensitivity")
    func topEdgeHorizontalInvert() {
        var config = AppConfiguration()
        config.bindings[.top] = EdgeBinding(
            isEnabled: true,
            action: .systemVolume,
            sensitivity: 2.0,
            invertDirection: true
        )
        var machine = EdgeSliderStateMachine()

        _ = machine.process(
            touches: [TouchSample(id: 3, x: 0.50, y: 0.96, phase: .making)],
            config: config,
            now: 1.0,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: false
        )
        let slide = machine.process(
            touches: [TouchSample(id: 3, x: 0.55, y: 0.96, phase: .touching)],
            config: config,
            now: 1.02,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: false
        )

        if slide.events.count == 2, case let .delta(edge, action, delta, _) = slide.events[1] {
            #expect(edge == .top)
            #expect(action == .systemVolume)
            #expect(abs(delta - (-0.10)) < 0.001)
        } else {
            Issue.record("Expected inverted horizontal delta")
        }
    }

    @Test("Inward swipe cancels candidate edge freeze")
    func inwardSwipeCancelsCandidate() {
        let config = AppConfiguration()
        var machine = EdgeSliderStateMachine()

        _ = machine.process(
            touches: [TouchSample(id: 2, x: 0.96, y: 0.50, phase: .making)],
            config: config,
            now: 1.0,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: false
        )

        let inward = machine.process(
            touches: [TouchSample(id: 2, x: 0.91, y: 0.505, phase: .touching)],
            config: config,
            now: 1.02,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: false
        )
        #expect(inward.shouldFreezeCursor == false)
        #expect(inward.visualState == .ignoredCenter)
    }

    @Test("Multi-finger touch does not engage edge slider")
    func multiFingerRejected() {
        let config = AppConfiguration()
        var machine = EdgeSliderStateMachine()

        let output = machine.process(
            touches: [
                TouchSample(id: 1, x: 0.96, y: 0.50, phase: .touching),
                TouchSample(id: 2, x: 0.85, y: 0.50, phase: .touching)
            ],
            config: config,
            now: 1.0,
            lastKeyEventTime: nil,
            isPrecisionModifierActive: false
        )
        #expect(output.shouldFreezeCursor == false)
        #expect(output.visualState == .ignoredCenter)
    }

    @Test("Typing cooldown and palm area suppress activation")
    func typingAndPalmGuards() {
        let config = AppConfiguration(typingCooldownMs: 300, palmAreaThreshold: 400)
        var machine = EdgeSliderStateMachine()

        let typingSuppressed = machine.process(
            touches: [TouchSample(id: 1, x: 0.96, y: 0.50, phase: .making)],
            config: config,
            now: 10.10,
            lastKeyEventTime: 10.00,
            isPrecisionModifierActive: false
        )
        #expect(typingSuppressed.shouldFreezeCursor == false)
        #expect(typingSuppressed.visualState == .suppressedTyping)

        _ = machine.reset()

        let palmSuppressed = machine.process(
            touches: [TouchSample(id: 2, x: 0.96, y: 0.50, phase: .making, majorAxis: 25, minorAxis: 20)],
            config: config,
            now: 11.0,
            lastKeyEventTime: 10.0,
            isPrecisionModifierActive: false
        )
        #expect(palmSuppressed.shouldFreezeCursor == false)
        #expect(palmSuppressed.visualState == .suppressedPalm)
    }

    @Test("Detent quantizer emits ticks across steps and end-stop at bounds")
    func detentQuantizerEvents() {
        var quantizer = DetentQuantizer()
        quantizer.reset(initialLevel: 0.50, steps: 10)

        #expect(quantizer.update(level: 0.54, steps: 10) == nil)
        #expect(quantizer.update(level: 0.61, steps: 10) == .tick)
        #expect(quantizer.update(level: 1.00, steps: 10) == .endStop)
        #expect(quantizer.update(level: 1.00, steps: 10) == nil)
    }

    @Test("Hardware controllers read levels safely without crashing")
    func hardwareControllerReadSafety() {
        let audio = AudioVolumeController().currentLevel
        let display = DisplayBrightnessController().currentLevel
        let keyboard = KeyboardBrightnessController().currentLevel
        let nightShift = NightShiftController().currentLevel

        for level in [audio, display, keyboard, nightShift].compactMap({ $0 }) {
            #expect(level >= 0 && level <= 1)
        }
    }

    @Test("MultitouchBridge trampoline does not nest thunks or grow stack across many frames")
    func multitouchBridgeConstantStackDepth() {
        defer {
            MultitouchBridge.setHandlerForTesting(nil, deviceID: 0)
        }

        let depths = OSAllocatedUnfairLock(initialState: [Int]())
        MultitouchBridge.setHandlerForTesting({ deviceID, _ in
            #expect(deviceID == 0x1234)
            var frames = [UnsafeMutableRawPointer?](repeating: nil, count: 128)
            let depth = Int(backtrace(&frames, 128))
            depths.withLock { $0.append(depth) }
        }, deviceID: 0x1234)

        for _ in 0..<8_000 {
            MultitouchBridge.invokeContactFrameTrampolineForTesting()
        }

        let recorded = depths.withLock { $0 }
        #expect(recorded.count == 8_000)
        #expect(recorded.first == recorded.last)
    }

    @Test("SliderCoordinator honors disabled start flags without reporting false-positive started state")
    func sliderCoordinatorPermissionGatedStart() {
        let coordinator = SliderCoordinator(
            configuration: AppConfiguration(),
            onHUDUpdate: { _ in },
            onVisualizerUpdate: { _ in }
        )

        let first = coordinator.start(startMultitouch: false, startEventTap: false)
        #expect(first.multitouchStarted == false)
        #expect(first.eventTapStarted == false)

        let second = coordinator.start(startMultitouch: false, startEventTap: false)
        #expect(second.multitouchStarted == false)
        #expect(second.eventTapStarted == false)
    }
}
