import CoreGraphics
import Foundation
import os

public final class ScrollZoomController: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<Double>(initialState: 0)

    public init() {}

    public func applyScrollDelta(_ normalizedDelta: Double, vertical: Bool) {
        let pixels = Int32((normalizedDelta * 1200.0).rounded())
        guard pixels != 0 else { return }

        let wheel1: Int32 = vertical ? pixels : 0
        let wheel2: Int32 = vertical ? 0 : pixels

        guard let event = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 2,
            wheel1: wheel1,
            wheel2: wheel2,
            wheel3: 0
        ) else { return }

        event.setIntegerValueField(.eventSourceUserData, value: CursorFreezer.syntheticEventTag)
        event.post(tap: .cgSessionEventTap)
    }

    public func resetZoomAccumulator() {
        lock.withLock { $0 = 0 }
    }

    public func applyZoomDelta(_ normalizedDelta: Double) -> Bool {
        let stepsToEmit: Int = lock.withLock { acc in
            acc += normalizedDelta
            let stepThreshold = 0.055
            var count = 0
            while acc >= stepThreshold {
                acc -= stepThreshold
                count += 1
            }
            while acc <= -stepThreshold {
                acc += stepThreshold
                count -= 1
            }
            return count
        }

        guard stepsToEmit != 0 else { return false }
        let zoomIn = stepsToEmit > 0
        let keyCode: CGKeyCode = zoomIn ? 24 : 27
        let repeats = min(abs(stepsToEmit), 4)

        for _ in 0..<repeats {
            postCommandKey(keyCode: keyCode)
        }
        return true
    }

    private func postCommandKey(keyCode: CGKeyCode) {
        guard
            let down = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
            let up = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false)
        else { return }

        down.flags = .maskCommand
        up.flags = .maskCommand
        down.setIntegerValueField(.eventSourceUserData, value: CursorFreezer.syntheticEventTag)
        up.setIntegerValueField(.eventSourceUserData, value: CursorFreezer.syntheticEventTag)

        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
    }
}
