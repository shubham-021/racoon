import RacoonCore
import SwiftUI

struct EdgeHUDView: View {
    let edge: EdgeSide
    let action: SliderAction
    let level: Double?

    var body: some View {
        Group {
            if edge.isVertical {
                verticalBody
            } else {
                horizontalBody
            }
        }
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(.white.opacity(0.22), lineWidth: 1)
        )
    }

    private var verticalBody: some View {
        VStack(spacing: 10) {
            Image(systemName: action.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)

            if let level {
                GeometryReader { proxy in
                    let clamped = min(max(level, 0), 1)
                    ZStack(alignment: .bottom) {
                        Capsule()
                            .fill(.primary.opacity(0.14))
                        Capsule()
                            .fill(.primary.opacity(0.88))
                            .frame(height: max(6, proxy.size.height * clamped))
                    }
                }
                .frame(width: 8)
                .frame(maxHeight: .infinity)

                Text("\(Int((min(max(level, 0), 1) * 100).rounded()))%")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } else {
                Text(action.displayName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var horizontalBody: some View {
        HStack(spacing: 12) {
            Image(systemName: action.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)

            if let level {
                GeometryReader { proxy in
                    let clamped = min(max(level, 0), 1)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.primary.opacity(0.14))
                        Capsule()
                            .fill(.primary.opacity(0.88))
                            .frame(width: max(6, proxy.size.width * clamped))
                    }
                }
                .frame(height: 8)
                .frame(maxWidth: .infinity)

                Text("\(Int((min(max(level, 0), 1) * 100).rounded()))%")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            } else {
                Text(action.displayName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CornerHUDView: View {
    let update: CornerHUDUpdate

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: update.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)

            VStack(alignment: .leading, spacing: 1) {
                Text(update.corner.displayName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(update.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(.white.opacity(0.22), lineWidth: 1)
        )
    }
}
