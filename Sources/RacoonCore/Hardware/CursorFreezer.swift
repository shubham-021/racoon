import ApplicationServices
import Foundation
import os

public final class CursorFreezer: @unchecked Sendable {
    public static let syntheticEventTag: Int64 = 0x5241434F

    private struct SendableBox<T>: @unchecked Sendable {
        let value: T
    }

    private struct State: Sendable {
        var isFrozen = false
        var frozenTimestamp: TimeInterval = 0
        var anchorLocation: CGPoint?
        var lastKeyDownTimestamp: TimeInterval?
        var isPrecisionModifierActive = false
        var armedCorner: TrackpadCorner?
        var swallowedMouseUpRawValue: UInt32?
        var swallowedMouseUpTimestamp: TimeInterval = 0
        var eventTap: SendableBox<CFMachPort>?
        var runLoop: SendableBox<CFRunLoop>?
        var isRunning = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private var tapThread: Thread?
    private var watchdogTimer: DispatchSourceTimer?
    private let onPanicUnlock: (@Sendable () -> Void)?
    private let onCornerTriggered: (@Sendable (TrackpadCorner) -> Void)?

    public init(
        onPanicUnlock: (@Sendable () -> Void)? = nil,
        onCornerTriggered: (@Sendable (TrackpadCorner) -> Void)? = nil
    ) {
        self.onPanicUnlock = onPanicUnlock
        self.onCornerTriggered = onCornerTriggered
    }

    deinit {
        stop()
    }

    public var lastKeyEventTime: TimeInterval? {
        state.withLock { $0.lastKeyDownTimestamp }
    }

    public var isPrecisionModifierActive: Bool {
        state.withLock { $0.isPrecisionModifierActive }
    }

    public var isFrozen: Bool {
        state.withLock { $0.isFrozen }
    }

    public var isRunning: Bool {
        state.withLock { $0.isRunning }
    }

    public func start() -> Bool {
        let alreadyRunning = state.withLock { $0.isRunning }
        if alreadyRunning { return true }

        let semaphore = DispatchSemaphore(value: 0)
        let startResult = OSAllocatedUnfairLock(initialState: false)

        let thread = Thread { [weak self] in
            guard let self else {
                semaphore.signal()
                return
            }

            let eventTypes: [CGEventType] = [
                .mouseMoved,
                .leftMouseDown,
                .leftMouseUp,
                .leftMouseDragged,
                .rightMouseDown,
                .rightMouseUp,
                .rightMouseDragged,
                .otherMouseDragged,
                .scrollWheel,
                .keyDown,
                .flagsChanged
            ]
            let mask = eventTypes.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }

            let userInfo = Unmanaged.passUnretained(self).toOpaque()
            guard let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: Self.eventTapCallback,
                userInfo: userInfo
            ) else {
                semaphore.signal()
                return
            }

            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            let runLoop = CFRunLoopGetCurrent()
            CFMachPortSetInvalidationCallBack(tap, nil)
            CFRunLoopAddSource(runLoop, source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)

            let tapBox = SendableBox(value: tap)
            let loopBox = runLoop.map { SendableBox(value: $0) }
            self.state.withLock {
                $0.eventTap = tapBox
                $0.runLoop = loopBox
                $0.isRunning = true
            }

            startResult.withLock { $0 = true }
            semaphore.signal()
            CFRunLoopRun()
        }

        thread.qualityOfService = .userInteractive
        thread.name = "com.racoon.eventtap"
        thread.start()
        tapThread = thread

        semaphore.wait()
        let createdSuccessfully = startResult.withLock { $0 }
        if createdSuccessfully {
            startWatchdog()
        }
        return createdSuccessfully
    }

    public func stop() {
        watchdogTimer?.cancel()
        watchdogTimer = nil

        let tapAndLoop: (SendableBox<CFMachPort>?, SendableBox<CFRunLoop>?) = state.withLock {
            let res = ($0.eventTap, $0.runLoop)
            $0.isFrozen = false
            $0.anchorLocation = nil
            $0.armedCorner = nil
            $0.swallowedMouseUpRawValue = nil
            $0.swallowedMouseUpTimestamp = 0
            $0.eventTap = nil
            $0.runLoop = nil
            $0.isRunning = false
            return res
        }

        if let tap = tapAndLoop.0?.value {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let loop = tapAndLoop.1?.value {
            CFRunLoopStop(loop)
        }
        tapThread = nil
    }

    public func setFrozen(_ frozen: Bool, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        let shouldWarpToAnchor: CGPoint? = state.withLock { s in
            if frozen {
                let wasFrozen = s.isFrozen
                s.isFrozen = true
                s.frozenTimestamp = now
                if !wasFrozen {
                    s.anchorLocation = CGEvent(source: nil)?.location
                }
                return nil
            } else {
                let anchor = s.isFrozen ? s.anchorLocation : nil
                s.isFrozen = false
                s.anchorLocation = nil
                return anchor
            }
        }

        // Restore any 1-frame initial drift if cursor moved right before freeze engaged.
        if let anchor = shouldWarpToAnchor, let current = CGEvent(source: nil)?.location {
            let dx = current.x - anchor.x
            let dy = current.y - anchor.y
            if (dx * dx + dy * dy) > 0.5 && (dx * dx + dy * dy) < 900.0 {
                CGWarpMouseCursorPosition(anchor)
            }
        }
    }

    public func refreshActiveTouch(now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        state.withLock { s in
            if s.isFrozen {
                s.frozenTimestamp = now
            }
        }
    }

    public func setArmedCorner(_ corner: TrackpadCorner?) {
        state.withLock { s in
            s.armedCorner = corner
        }
    }

    private func startWatchdog() {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .userInteractive))
        timer.schedule(deadline: .now() + .milliseconds(50), repeating: .milliseconds(50))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime
            let timedOut = self.state.withLock { s -> Bool in
                if s.swallowedMouseUpRawValue != nil && (now - s.swallowedMouseUpTimestamp) > 2.0 {
                    s.swallowedMouseUpRawValue = nil
                    s.swallowedMouseUpTimestamp = 0
                }
                if s.isFrozen && (now - s.frozenTimestamp) > 0.25 {
                    s.isFrozen = false
                    s.anchorLocation = nil
                    return true
                }
                return false
            }
            if timedOut {
                self.onPanicUnlock?()
            }
        }
        timer.resume()
        watchdogTimer = timer
    }

    private static let eventTapCallback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else {
            return Unmanaged.passUnretained(event)
        }
        let freezer = Unmanaged<CursorFreezer>.fromOpaque(refcon).takeUnretainedValue()

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let tap = freezer.state.withLock { $0.eventTap }
            if let tap {
                CGEvent.tapEnable(tap: tap.value, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if event.getIntegerValueField(.eventSourceUserData) == CursorFreezer.syntheticEventTag {
            return Unmanaged.passUnretained(event)
        }

        let now = ProcessInfo.processInfo.systemUptime

        switch type {
        case .keyDown:
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let unlockedByEscape = freezer.state.withLock { s -> Bool in
                s.lastKeyDownTimestamp = now
                if keyCode == 53 && s.isFrozen {
                    s.isFrozen = false
                    s.anchorLocation = nil
                    s.armedCorner = nil
                    s.swallowedMouseUpRawValue = nil
                    return true
                }
                return false
            }
            if unlockedByEscape {
                freezer.onPanicUnlock?()
            }
            return Unmanaged.passUnretained(event)

        case .flagsChanged:
            let flags = event.flags
            let precision = flags.contains(.maskShift) || flags.contains(.maskAlternate)
            freezer.state.withLock { $0.isPrecisionModifierActive = precision }
            return Unmanaged.passUnretained(event)

        case .leftMouseDown, .rightMouseDown:
            let triggeredCorner = freezer.state.withLock { s -> TrackpadCorner? in
                guard let corner = s.armedCorner else { return nil }
                s.swallowedMouseUpRawValue = (type == .leftMouseDown)
                    ? CGEventType.leftMouseUp.rawValue
                    : CGEventType.rightMouseUp.rawValue
                s.swallowedMouseUpTimestamp = now
                return corner
            }
            if let triggeredCorner {
                freezer.onCornerTriggered?(triggeredCorner)
                return nil
            }
            return Unmanaged.passUnretained(event)

        case .leftMouseUp, .rightMouseUp:
            let shouldSwallow = freezer.state.withLock { s -> Bool in
                if s.swallowedMouseUpRawValue == type.rawValue {
                    s.swallowedMouseUpRawValue = nil
                    s.swallowedMouseUpTimestamp = 0
                    return true
                }
                return false
            }
            if shouldSwallow {
                return nil
            }
            return Unmanaged.passUnretained(event)

        case .leftMouseDragged, .rightMouseDragged:
            let shouldSwallow = freezer.state.withLock { s -> Bool in
                if s.isFrozen { return true }
                if let pendingRaw = s.swallowedMouseUpRawValue {
                    let expectedDrag = (pendingRaw == CGEventType.leftMouseUp.rawValue)
                        ? CGEventType.leftMouseDragged.rawValue
                        : CGEventType.rightMouseDragged.rawValue
                    if type.rawValue == expectedDrag && (now - s.swallowedMouseUpTimestamp) < 2.0 {
                        return true
                    }
                }
                return false
            }
            if shouldSwallow {
                return nil
            }
            return Unmanaged.passUnretained(event)

        case .mouseMoved, .otherMouseDragged, .scrollWheel:
            let frozen = freezer.state.withLock { $0.isFrozen }
            if frozen {
                return nil
            }
            return Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }
}
