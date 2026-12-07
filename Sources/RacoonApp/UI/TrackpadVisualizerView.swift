import RacoonCore
import SwiftUI

struct TrackpadVisualizerView: View {
    enum Mode {
        case edges
        case corners
    }

    let configuration: AppConfiguration
    let snapshot: VisualizerSnapshot
    var mode: Mode = .edges
    @Binding var selectedEdge: EdgeSide
    @Binding var selectedCorner: TrackpadCorner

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

                    cornerBox(.topLeft, in: size)
                    cornerBox(.topRight, in: size)
                    cornerBox(.bottomLeft, in: size)
                    cornerBox(.bottomRight, in: size)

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
            .allowsHitTesting(mode == .edges)
            .onTapGesture {
                selectedEdge = side
            }
    }

    @ViewBuilder
    private func cornerBox(_ corner: TrackpadCorner, in size: CGSize) -> some View {
        let binding = configuration.binding(for: corner)
        let isSelected = mode == .corners && selectedCorner == corner
        let isArmed = snapshot.activeCorner == corner && snapshot.visualState == .cornerArmed
        let rect = cornerRect(for: corner, binding: binding, in: size)

        let fillColor: Color = {
            if isArmed { return .green.opacity(0.50) }
            if !binding.isActive {
                return mode == .corners ? .secondary.opacity(0.14) : .clear
            }
            if isSelected { return .accentColor.opacity(0.38) }
            return mode == .corners ? .accentColor.opacity(0.20) : .accentColor.opacity(0.14)
        }()

        let strokeColor: Color = {
            if isArmed { return .green }
            if isSelected { return .accentColor }
            if binding.isActive { return .accentColor.opacity(0.55) }
            if mode == .corners { return .secondary.opacity(0.28) }
            return .clear
        }()

        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(fillColor)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: isSelected || isArmed ? 1.5 : 1)
            )
            .overlay {
                if mode == .corners || binding.isActive {
                    Image(systemName: binding.isActive ? binding.actionKind.symbolName : "plus")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isArmed ? .green : (binding.isActive ? Color.accentColor : .secondary))
                }
            }
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
            .contentShape(Rectangle())
            .allowsHitTesting(mode == .corners)
            .onTapGesture {
                if mode == .corners {
                    selectedCorner = corner
                }
            }
    }

    private func cornerRect(for corner: TrackpadCorner, binding: CornerBinding, in size: CGSize) -> CGRect {
        let ratio = CGFloat(binding.zoneSizePercent)
        let w = max(24, size.width * ratio - 4)
        let h = max(22, size.height * ratio - 4)

        switch corner {
        case .topLeft:
            return CGRect(x: 4, y: 4, width: w, height: h)
        case .topRight:
            return CGRect(x: size.width - w - 4, y: 4, width: w, height: h)
        case .bottomLeft:
            return CGRect(x: 4, y: size.height - h - 4, width: w, height: h)
        case .bottomRight:
            return CGRect(x: size.width - w - 4, y: size.height - h - 4, width: w, height: h)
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
        case .engaged, .candidate, .cornerArmed: .green
        case .suppressedPalm, .suppressedTyping: .orange
        case .ignoredCenter, .idle, .disabled: .accentColor
        }
    }

    private var statusLabel: String {
        switch snapshot.visualState {
        case .idle:
            return mode == .corners ? "Click any trackpad corner to test" : "Touch any trackpad edge to test"
        case .candidate:
            return "Edge detected (\(snapshot.activeEdge?.displayName ?? ""))"
        case .engaged:
            let edgeName = snapshot.activeEdge?.displayName ?? ""
            let actionName = snapshot.activeEdge.map { configuration.binding(for: $0).action.displayName } ?? ""
            return "Active: \(edgeName) -> \(actionName)"
        case .cornerArmed:
            let cornerName = snapshot.activeCorner?.displayName ?? ""
            let actionName = snapshot.activeCorner.map { configuration.binding(for: $0).summaryLabel } ?? ""
            return "Corner armed: \(cornerName) -> \(actionName) (click to run)"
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
        case .cornerArmed: "cursorarrow.click"
        case .suppressedPalm, .suppressedTyping: "hand.raised.fill"
        case .disabled: "pause.circle"
        case .idle, .ignoredCenter: "hand.point.up.left"
        }
    }

    private var statusColor: Color {
        switch snapshot.visualState {
        case .engaged, .candidate, .cornerArmed: .green
        case .suppressedPalm, .suppressedTyping: .orange
        case .disabled, .idle, .ignoredCenter: .secondary
        }
    }
}
