import Foundation

public enum SliderAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case keyboardBrightness
    case displayBrightness
    case systemVolume
    case nightShift
    case smoothScroll
    case zoom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: "Disabled"
        case .keyboardBrightness: "Keyboard Brightness"
        case .displayBrightness: "Display Brightness"
        case .systemVolume: "System Volume"
        case .nightShift: "Night Shift Warmth"
        case .smoothScroll: "Smooth Scroll"
        case .zoom: "Zoom"
        }
    }

    public var symbolName: String {
        switch self {
        case .none: "slash.circle"
        case .keyboardBrightness: "light.max"
        case .displayBrightness: "sun.max.fill"
        case .systemVolume: "speaker.wave.2.fill"
        case .nightShift: "moon.stars.fill"
        case .smoothScroll: "arrow.up.and.down"
        case .zoom: "plus.magnifyingglass"
        }
    }

    public var isContinuousLevel: Bool {
        switch self {
        case .keyboardBrightness, .displayBrightness, .systemVolume, .nightShift:
            true
        case .none, .smoothScroll, .zoom:
            false
        }
    }

    public var detentStepCount: Int {
        switch self {
        case .none: 0
        case .keyboardBrightness, .displayBrightness, .systemVolume: 16
        case .nightShift: 20
        case .smoothScroll, .zoom: 24
        }
    }
}
