import Foundation

public enum EngineVisualState: String, Sendable, Equatable {
    case idle
    case candidate
    case engaged
    case cornerArmed
    case ignoredCenter
    case suppressedTyping
    case suppressedPalm
    case disabled
}

public enum EdgeSliderEvent: Sendable, Equatable {
    case engaged(edge: EdgeSide, action: SliderAction)
    case delta(edge: EdgeSide, action: SliderAction, normalizedDelta: Double, hapticsEnabled: Bool)
    case released(edge: EdgeSide, action: SliderAction)
}

public struct EdgeFrameOutput: Sendable, Equatable {
    public let shouldFreezeCursor: Bool
    public let visualState: EngineVisualState
    public let activeEdge: EdgeSide?
    public let armedCorner: TrackpadCorner?
    public let events: [EdgeSliderEvent]

    public init(
        shouldFreezeCursor: Bool,
        visualState: EngineVisualState,
        activeEdge: EdgeSide?,
        armedCorner: TrackpadCorner? = nil,
        events: [EdgeSliderEvent]
    ) {
        self.shouldFreezeCursor = shouldFreezeCursor
        self.visualState = visualState
        self.activeEdge = activeEdge
        self.armedCorner = armedCorner
        self.events = events
    }
}

public struct EdgeSliderStateMachine: Sendable {
    private enum PhaseState: Equatable {
        case idle
        case ignored(fingerID: Int32, reason: EngineVisualState)
        case cornerArmed(fingerID: Int32, corner: TrackpadCorner, startX: Float, startY: Float)
        case candidate(fingerID: Int32, edge: EdgeSide, startX: Float, startY: Float, lastX: Float, lastY: Float)
        case engaged(fingerID: Int32, edge: EdgeSide, lastX: Float, lastY: Float)
    }

    private static let activationTravelThreshold: Float = 0.012
    private static let inwardCancelThreshold: Float = 0.025
    private static let cornerDragCancelThreshold: Float = 0.045

    private var state: PhaseState = .idle

    public init() {}

    public mutating func reset() -> EdgeFrameOutput {
        let releaseEvents: [EdgeSliderEvent] = []
        state = .idle
        return EdgeFrameOutput(shouldFreezeCursor: false, visualState: .idle, activeEdge: nil, events: releaseEvents)
    }

    public mutating func process(
        touches: [TouchSample],
        config: AppConfiguration,
        now: TimeInterval,
        lastKeyEventTime: TimeInterval?,
        isPrecisionModifierActive: Bool
    ) -> EdgeFrameOutput {
        guard config.isGloballyEnabled else {
            return transitionToIdle(config: config, visualState: .disabled)
        }

        let activeContacts = touches.filter { $0.phase.isActiveContact }

        if activeContacts.isEmpty {
            return transitionToIdle(config: config, visualState: .idle)
        }

        // Require single-finger contact so native two-finger scrolling and pinches near edges are never hijacked.
        if activeContacts.count > 1 {
            return transitionToIdle(config: config, visualState: .ignoredCenter)
        }

        let touch = activeContacts[0]

        switch state {
        case .idle:
            return handleInitialContact(
                touch,
                config: config,
                now: now,
                lastKeyEventTime: lastKeyEventTime
            )

        case let .ignored(fingerID, reason):
            if fingerID != touch.id {
                return handleInitialContact(
                    touch,
                    config: config,
                    now: now,
                    lastKeyEventTime: lastKeyEventTime
                )
            }
            return EdgeFrameOutput(shouldFreezeCursor: false, visualState: reason, activeEdge: nil, events: [])

        case let .cornerArmed(fingerID, corner, startX, startY):
            if fingerID != touch.id {
                state = .idle
                return handleInitialContact(
                    touch,
                    config: config,
                    now: now,
                    lastKeyEventTime: lastKeyEventTime
                )
            }

            guard config.binding(for: corner).isActive else {
                state = .idle
                return EdgeFrameOutput(shouldFreezeCursor: false, visualState: .idle, activeEdge: nil, events: [])
            }

            if touch.ellipseArea > config.palmAreaThreshold {
                state = .ignored(fingerID: touch.id, reason: .suppressedPalm)
                return EdgeFrameOutput(shouldFreezeCursor: false, visualState: .suppressedPalm, activeEdge: nil, events: [])
            }

            let travel = hypot(touch.x - startX, touch.y - startY)
            if travel > Self.cornerDragCancelThreshold || Self.matchingCorner(forX: touch.x, y: touch.y, config: config) != corner {
                state = .ignored(fingerID: touch.id, reason: .ignoredCenter)
                return EdgeFrameOutput(shouldFreezeCursor: false, visualState: .ignoredCenter, activeEdge: nil, events: [])
            }

            return EdgeFrameOutput(
                shouldFreezeCursor: false,
                visualState: .cornerArmed,
                activeEdge: nil,
                armedCorner: corner,
                events: []
            )

        case let .candidate(fingerID, edge, startX, startY, _, _):
            if fingerID != touch.id {
                state = .idle
                return handleInitialContact(
                    touch,
                    config: config,
                    now: now,
                    lastKeyEventTime: lastKeyEventTime
                )
            }

            let binding = config.binding(for: edge)
            guard binding.isActive else {
                state = .idle
                return EdgeFrameOutput(shouldFreezeCursor: false, visualState: .idle, activeEdge: nil, events: [])
            }

            if touch.ellipseArea > config.palmAreaThreshold {
                state = .ignored(fingerID: touch.id, reason: .suppressedPalm)
                return EdgeFrameOutput(shouldFreezeCursor: false, visualState: .suppressedPalm, activeEdge: nil, events: [])
            }

            let dx = touch.x - startX
            let dy = touch.y - startY
            let alongTravel = edge.isVertical ? abs(dy) : abs(dx)
            let perpendicularTravel = edge.isVertical ? abs(dx) : abs(dy)

            if perpendicularTravel > Self.inwardCancelThreshold && perpendicularTravel > alongTravel * 1.35 {
                state = .ignored(fingerID: touch.id, reason: .ignoredCenter)
                return EdgeFrameOutput(shouldFreezeCursor: false, visualState: .ignoredCenter, activeEdge: nil, events: [])
            }

            if alongTravel >= Self.activationTravelThreshold {
                state = .engaged(fingerID: touch.id, edge: edge, lastX: touch.x, lastY: touch.y)
                let initialDelta = scaledDelta(
                    dx: dx,
                    dy: dy,
                    edge: edge,
                    binding: binding,
                    precision: config.precisionModifierEnabled && isPrecisionModifierActive
                )
                var events: [EdgeSliderEvent] = [.engaged(edge: edge, action: binding.action)]
                if initialDelta != 0 {
                    events.append(.delta(edge: edge, action: binding.action, normalizedDelta: initialDelta, hapticsEnabled: binding.hapticsEnabled))
                }
                return EdgeFrameOutput(
                    shouldFreezeCursor: config.freezeCursorDuringSlide,
                    visualState: .engaged,
                    activeEdge: edge,
                    events: events
                )
            }

            state = .candidate(fingerID: fingerID, edge: edge, startX: startX, startY: startY, lastX: touch.x, lastY: touch.y)
            return EdgeFrameOutput(
                shouldFreezeCursor: config.freezeCursorDuringSlide,
                visualState: .candidate,
                activeEdge: edge,
                events: []
            )

        case let .engaged(fingerID, edge, lastX, lastY):
            let binding = config.binding(for: edge)
            if fingerID != touch.id {
                var events: [EdgeSliderEvent] = [.released(edge: edge, action: binding.action)]
                state = .idle
                let next = handleInitialContact(
                    touch,
                    config: config,
                    now: now,
                    lastKeyEventTime: lastKeyEventTime
                )
                events.append(contentsOf: next.events)
                return EdgeFrameOutput(
                    shouldFreezeCursor: next.shouldFreezeCursor,
                    visualState: next.visualState,
                    activeEdge: next.activeEdge,
                    events: events
                )
            }

            guard binding.isActive else {
                state = .idle
                return EdgeFrameOutput(
                    shouldFreezeCursor: false,
                    visualState: .idle,
                    activeEdge: nil,
                    events: [.released(edge: edge, action: binding.action)]
                )
            }

            let dx = touch.x - lastX
            let dy = touch.y - lastY
            state = .engaged(fingerID: fingerID, edge: edge, lastX: touch.x, lastY: touch.y)

            let delta = scaledDelta(
                dx: dx,
                dy: dy,
                edge: edge,
                binding: binding,
                precision: config.precisionModifierEnabled && isPrecisionModifierActive
            )

            var events: [EdgeSliderEvent] = []
            if delta != 0 {
                events.append(.delta(edge: edge, action: binding.action, normalizedDelta: delta, hapticsEnabled: binding.hapticsEnabled))
            }

            return EdgeFrameOutput(
                shouldFreezeCursor: config.freezeCursorDuringSlide,
                visualState: .engaged,
                activeEdge: edge,
                events: events
            )
        }
    }

    public static func matchingEdge(forX x: Float, y: Float, config: AppConfiguration) -> EdgeSide? {
        var bestMatch: (side: EdgeSide, depth: Double)?

        for side in EdgeSide.allCases {
            let binding = config.binding(for: side)
            guard binding.isActive else { continue }

            let width = binding.zoneWidthPercent
            let margin = binding.cornerDeadZonePercent
            let fx = Double(x)
            let fy = Double(y)

            let depth: Double?
            switch side {
            case .left:
                depth = (fx <= width && fy >= margin && fy <= (1.0 - margin)) ? (width - fx) : nil
            case .right:
                depth = (fx >= (1.0 - width) && fy >= margin && fy <= (1.0 - margin)) ? (fx - (1.0 - width)) : nil
            case .bottom:
                depth = (fy <= width && fx >= margin && fx <= (1.0 - margin)) ? (width - fy) : nil
            case .top:
                depth = (fy >= (1.0 - width) && fx >= margin && fx <= (1.0 - margin)) ? (fy - (1.0 - width)) : nil
            }

            if let depth {
                if bestMatch == nil || depth > bestMatch!.depth {
                    bestMatch = (side, depth)
                }
            }
        }

        return bestMatch?.side
    }

    public static func matchingCorner(forX x: Float, y: Float, config: AppConfiguration) -> TrackpadCorner? {
        var bestMatch: (corner: TrackpadCorner, depth: Double)?
        let fx = Double(x)
        let fy = Double(y)

        for corner in TrackpadCorner.allCases {
            let binding = config.binding(for: corner)
            guard binding.isActive else { continue }

            let size = binding.zoneSizePercent
            let depth: Double?
            switch corner {
            case .topLeft:
                depth = (fx <= size && fy >= (1.0 - size)) ? min(size - fx, fy - (1.0 - size)) : nil
            case .topRight:
                depth = (fx >= (1.0 - size) && fy >= (1.0 - size)) ? min(fx - (1.0 - size), fy - (1.0 - size)) : nil
            case .bottomLeft:
                depth = (fx <= size && fy <= size) ? min(size - fx, size - fy) : nil
            case .bottomRight:
                depth = (fx >= (1.0 - size) && fy <= size) ? min(fx - (1.0 - size), size - fy) : nil
            }

            if let depth {
                if bestMatch == nil || depth > bestMatch!.depth {
                    bestMatch = (corner, depth)
                }
            }
        }

        return bestMatch?.corner
    }

    private mutating func handleInitialContact(
        _ touch: TouchSample,
        config: AppConfiguration,
        now: TimeInterval,
        lastKeyEventTime: TimeInterval?
    ) -> EdgeFrameOutput {
        if let lastKey = lastKeyEventTime, config.typingCooldownMs > 0 {
            let elapsedMs = (now - lastKey) * 1000.0
            if elapsedMs >= 0 && elapsedMs < Double(config.typingCooldownMs) {
                state = .ignored(fingerID: touch.id, reason: .suppressedTyping)
                return EdgeFrameOutput(shouldFreezeCursor: false, visualState: .suppressedTyping, activeEdge: nil, events: [])
            }
        }

        if touch.ellipseArea > config.palmAreaThreshold {
            state = .ignored(fingerID: touch.id, reason: .suppressedPalm)
            return EdgeFrameOutput(shouldFreezeCursor: false, visualState: .suppressedPalm, activeEdge: nil, events: [])
        }

        if let corner = Self.matchingCorner(forX: touch.x, y: touch.y, config: config) {
            state = .cornerArmed(fingerID: touch.id, corner: corner, startX: touch.x, startY: touch.y)
            return EdgeFrameOutput(
                shouldFreezeCursor: false,
                visualState: .cornerArmed,
                activeEdge: nil,
                armedCorner: corner,
                events: []
            )
        }

        guard let edge = Self.matchingEdge(forX: touch.x, y: touch.y, config: config) else {
            state = .ignored(fingerID: touch.id, reason: .ignoredCenter)
            return EdgeFrameOutput(shouldFreezeCursor: false, visualState: .ignoredCenter, activeEdge: nil, events: [])
        }

        state = .candidate(
            fingerID: touch.id,
            edge: edge,
            startX: touch.x,
            startY: touch.y,
            lastX: touch.x,
            lastY: touch.y
        )
        return EdgeFrameOutput(
            shouldFreezeCursor: config.freezeCursorDuringSlide,
            visualState: .candidate,
            activeEdge: edge,
            events: []
        )
    }

    private mutating func transitionToIdle(config: AppConfiguration, visualState: EngineVisualState) -> EdgeFrameOutput {
        var events: [EdgeSliderEvent] = []
        if case let .engaged(_, edge, _, _) = state {
            events.append(.released(edge: edge, action: config.binding(for: edge).action))
        }
        state = .idle
        return EdgeFrameOutput(shouldFreezeCursor: false, visualState: visualState, activeEdge: nil, events: events)
    }

    private func scaledDelta(
        dx: Float,
        dy: Float,
        edge: EdgeSide,
        binding: EdgeBinding,
        precision: Bool
    ) -> Double {
        let raw = edge.isVertical ? Double(dy) : Double(dx)
        let direction = binding.invertDirection ? -1.0 : 1.0
        let precisionScale = precision ? 0.25 : 1.0
        return raw * direction * binding.sensitivity * precisionScale
    }
}
