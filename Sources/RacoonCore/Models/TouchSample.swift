import Foundation

public enum TouchPhase: Int32, Sendable, Equatable {
    case notTouching = 0
    case starting = 1
    case hovering = 2
    case making = 3
    case touching = 4
    case breaking = 5
    case lingering = 6
    case leaving = 7

    public var isActiveContact: Bool {
        switch self {
        case .making, .touching, .lingering:
            true
        case .notTouching, .starting, .hovering, .breaking, .leaving:
            false
        }
    }

    public var isEnding: Bool {
        switch self {
        case .notTouching, .breaking, .leaving:
            true
        case .starting, .hovering, .making, .touching, .lingering:
            false
        }
    }
}

public struct TouchSample: Sendable, Equatable {
    public let id: Int32
    public let x: Float
    public let y: Float
    public let phase: TouchPhase
    public let majorAxis: Float
    public let minorAxis: Float
    public let zTotal: Float
    public let timestamp: TimeInterval

    public init(
        id: Int32,
        x: Float,
        y: Float,
        phase: TouchPhase,
        majorAxis: Float = 8.0,
        minorAxis: Float = 8.0,
        zTotal: Float = 1.0,
        timestamp: TimeInterval = 0
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.phase = phase
        self.majorAxis = majorAxis
        self.minorAxis = minorAxis
        self.zTotal = zTotal
        self.timestamp = timestamp
    }

    public var ellipseArea: Float {
        majorAxis * minorAxis
    }
}
