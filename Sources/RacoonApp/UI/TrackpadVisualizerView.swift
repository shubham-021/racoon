import RacoonCore
import SwiftUI

struct TrackpadVisualizerView: View {
    let configuration: AppConfiguration
    let snapshot: VisualizerSnapshot
    @Binding var selectedEdge: EdgeSide

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                let size = proxy.size
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(.secondary.opacity(0.35), lineWidth: 1.5)
                        )

                    edgeBand(.left, in: size)
                    edgeBand(.right, in: size)
                    edgeBand(.top, in: size)
                    edgeBand(.bottom, in: size)

                    ForEach(snapshot.touches, id: \.id) { touch in
                        let point = CGPoint(
                            x: CGFloat(touch.x) * size.width,
                            y: CGFloat(1.0 - touch.y) * size.height
                        )
                        let radius = max(12, CGFloat(touch.majorAxis) * 1.4)
                        Circle()
                            .fill(touchColor(for: snapshot.visualState).opacity(0.35))
                            .overlay(
                                Circle()
                                    .strokeBorder(touchColor(for: snapshot.visualState), lineWidth: 2)
                            )
                            .frame(width: radius * 2, height: radius * 2)
                            .position(point)
                    }
                }
            }
            .aspectRatio(1.58, contentMode: .fit)
            .frame(maxWidth: 420)

            HStack(spacing: 12) {
                Label(statusLabel, systemImage: statusSymbol)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(statusColor)

                if let touch = snapshot.touches.first {
                    Text(String(format: "x: %.2f  y: %.2f  area: %.0f", touch.x, touch.y, touch.ellipseArea))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func edgeBand(_ side: EdgeSide, in size: CGSize) -> some View {
        let binding = configuration.binding(for: side)
        let isSelected = selectedEdge == side
        let isEngaged = snapshot.activeEdge == side && (snapshot.visualState == .engaged || snapshot.visualState == .candidate)
        let rect = bandRect(for: side, binding: binding, in: size)

        let fillColor: Color = {
            if isEngaged { return .green.opacity(0.45) }
            if !binding.isActive { return .secondary.opacity(0.10) }
            if isSelected { return .accentColor.opacity(0.35) }
            return .accentColor.opacity(0.18)
        }()

        let strokeColor: Color = {
            if isEngaged { return .green }
            if isSelected { return .accentColor }
            return .clear
        }()

        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(fillColor)
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: 1.5)
            )
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
            .contentShape(Rectangle())
            .onTapGesture {
                selectedEdge = side
            }
    }

    private func bandRect(for side: EdgeSide, binding: EdgeBinding, in size: CGSize) -> CGRect {
        let w = CGFloat(binding.zoneWidthPercent)
        let m = CGFloat(binding.cornerDeadZonePercent)
        let activeSpanRatio = max(0.1, 1.0 - 2.0 * m)

        switch side {
        case .left:
            return CGRect(
                x: 4,
                y: size.height * m + 2,
                width: max(10, size.width * w - 4),
                height: max(12, size.height * activeSpanRatio - 4)
            )
        case .right:
            let bandW = max(10, size.width * w - 4)
            return CGRect(
                x: size.width - bandW - 4,
                y: size.height * m + 2,
                width: bandW,
                height: max(12, size.height * activeSpanRatio - 4)
            )
        case .top:
            return CGRect(
                x: size.width * m + 2,
                y: 4,
                width: max(12, size.width * activeSpanRatio - 4),
                height: max(10, size.height * w - 4)
            )
        case .bottom:
            let bandH = max(10, size.height * w - 4)
            return CGRect(
                x: size.width * m + 2,
                y: size.height - bandH - 4,
                width: max(12, size.width * activeSpanRatio - 4),
                height: bandH
            )
        }
    }

    private func touchColor(for state: EngineVisualState) -> Color {
        switch state {
        case .engaged, .candidate: .green
        case .suppressedPalm, .suppressedTyping: .orange
        case .ignoredCenter, .idle, .disabled: .accentColor
        }
    }

    private var statusLabel: String {
        switch snapshot.visualState {
        case .idle:
            return "Touch any trackpad edge to test"
        case .candidate:
            return "Edge detected (\(snapshot.activeEdge?.displayName ?? ""))"
        case .engaged:
            let edgeName = snapshot.activeEdge?.displayName ?? ""
            let actionName = snapshot.activeEdge.map { configuration.binding(for: $0).action.displayName } ?? ""
            return "Active: \(edgeName) -> \(actionName)"
        case .ignoredCenter:
            return "Ignored (center / multi-finger touch)"
        case .suppressedTyping:
            return "Suppressed (typing cooldown)"
        case .suppressedPalm:
            return "Suppressed (palm contact area)"
        case .disabled:
            return "Globally paused"
        }
    }

    private var statusSymbol: String {
        switch snapshot.visualState {
        case .engaged, .candidate: "checkmark.circle.fill"
        case .suppressedPalm, .suppressedTyping: "hand.raised.fill"
        case .disabled: "pause.circle"
        case .idle, .ignoredCenter: "hand.point.up.left"
        }
    }

    private var statusColor: Color {
        switch snapshot.visualState {
        case .engaged, .candidate: .green
        case .suppressedPalm, .suppressedTyping: .orange
        case .disabled, .idle, .ignoredCenter: .secondary
        }
    }
}
