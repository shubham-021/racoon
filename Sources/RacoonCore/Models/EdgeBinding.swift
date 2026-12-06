import Foundation

public struct EdgeBinding: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var action: SliderAction
    public var zoneWidthPercent: Double
    public var cornerDeadZonePercent: Double
    public var sensitivity: Double
    public var invertDirection: Bool
    public var hapticsEnabled: Bool

    public init(
        isEnabled: Bool = true,
        action: SliderAction = .none,
        zoneWidthPercent: Double = 0.08,
        cornerDeadZonePercent: Double = 0.10,
        sensitivity: Double = 1.0,
        invertDirection: Bool = false,
        hapticsEnabled: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.action = action
        self.zoneWidthPercent = min(max(zoneWidthPercent, 0.03), 0.25)
        self.cornerDeadZonePercent = min(max(cornerDeadZonePercent, 0.0), 0.30)
        self.sensitivity = min(max(sensitivity, 0.3), 3.0)
        self.invertDirection = invertDirection
        self.hapticsEnabled = hapticsEnabled
    }

    public var isActive: Bool {
        isEnabled && action != .none
    }
}

public struct AppConfiguration: Codable, Equatable, Sendable {
    public var isGloballyEnabled: Bool
    public var freezeCursorDuringSlide: Bool
    public var hudEnabled: Bool
    public var precisionModifierEnabled: Bool
    public var typingCooldownMs: Int
    public var palmAreaThreshold: Float
    public var bindings: [EdgeSide: EdgeBinding]

    public init(
        isGloballyEnabled: Bool = true,
        freezeCursorDuringSlide: Bool = true,
        hudEnabled: Bool = true,
        precisionModifierEnabled: Bool = true,
        typingCooldownMs: Int = 250,
        palmAreaThreshold: Float = 420.0,
        bindings: [EdgeSide: EdgeBinding] = AppConfiguration.defaultBindings
    ) {
        self.isGloballyEnabled = isGloballyEnabled
        self.freezeCursorDuringSlide = freezeCursorDuringSlide
        self.hudEnabled = hudEnabled
        self.precisionModifierEnabled = precisionModifierEnabled
        self.typingCooldownMs = max(0, typingCooldownMs)
        self.palmAreaThreshold = max(50.0, palmAreaThreshold)
        self.bindings = bindings
    }

    public static let defaultBindings: [EdgeSide: EdgeBinding] = [
        .right: EdgeBinding(isEnabled: true, action: .keyboardBrightness),
        .left: EdgeBinding(isEnabled: true, action: .displayBrightness),
        .top: EdgeBinding(isEnabled: true, action: .systemVolume),
        .bottom: EdgeBinding(isEnabled: false, action: .smoothScroll)
    ]

    public func binding(for side: EdgeSide) -> EdgeBinding {
        bindings[side] ?? EdgeBinding(isEnabled: false, action: .none)
    }
}
