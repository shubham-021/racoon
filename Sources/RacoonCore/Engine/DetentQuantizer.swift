import Foundation

public struct DetentQuantizer: Sendable {
    public enum Event: Equatable, Sendable {
        case tick
        case endStop
    }

    private var lastStepIndex: Int?
    private var lastWasBoundary = false

    public init() {}

    public mutating func reset(initialLevel: Double? = nil, steps: Int = 16) {
        guard let initialLevel, steps > 0 else {
            lastStepIndex = nil
            lastWasBoundary = false
            return
        }
        let clamped = min(max(initialLevel, 0.0), 1.0)
        lastStepIndex = Int(floor(clamped * Double(steps)))
        lastWasBoundary = clamped <= 0.0001 || clamped >= 0.9999
    }

    public mutating func update(level: Double, steps: Int) -> Event? {
        guard steps > 0 else { return nil }
        let clamped = min(max(level, 0.0), 1.0)
        let isBoundary = clamped <= 0.0001 || clamped >= 0.9999
        let stepIndex = Int(floor(clamped * Double(steps)))

        defer {
            lastStepIndex = stepIndex
            lastWasBoundary = isBoundary
        }

        if isBoundary && !lastWasBoundary {
            return .endStop
        }
        if let prev = lastStepIndex, prev != stepIndex {
            return .tick
        }
        return nil
    }
}
