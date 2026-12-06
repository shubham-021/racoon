import Foundation

public enum EdgeSide: String, CaseIterable, Codable, Identifiable, Sendable {
    case left
    case right
    case top
    case bottom

    public var id: String { rawValue }

    public var isVertical: Bool {
        self == .left || self == .right
    }

    public var displayName: String {
        switch self {
        case .left: "Left Edge"
        case .right: "Right Edge"
        case .top: "Top Edge"
        case .bottom: "Bottom Edge"
        }
    }
}
