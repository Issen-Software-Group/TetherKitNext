import SwiftUI
import TetherKitNextIPC
import TetherKitNextUIModel

/// The top of the overview: the menu bar panel laid out sideways. The device and the round button on the left; on the
/// right the state in the inverse color (`Design.inverse`), with the live chart while connected. Everything else goes
/// into the cards below.
struct StatusHeroCard: View {
    var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    private static let controlsWidth: CGFloat = 220
    private static let minimumHeight: CGFloat = 212

    private var runState: RunState { model.status.runState }
    private var isRunning: Bool { runState == .running }

    var body: some View {
        let style = Design.inverse(colorScheme)
        HStack(spacing: 0) {
            // The button is centered on its own, level with the text on the right; the name sits in the middle of the
            // space above it. Centered together, the name would push the button below the middle.
            VStack(spacing: 0) {
                DeviceNameLabel(model: model)
                    .frame(maxHeight: .infinity)
                PowerButton(model: model)
                Spacer(minLength: 0)
                    .frame(maxHeight: .infinity)
            }
            .padding(.horizontal, Design.Spacing.medium)
            .frame(width: Self.controlsWidth)
            .frame(minHeight: Self.minimumHeight, maxHeight: .infinity)
            .background(.regularMaterial)

            VStack(alignment: .leading, spacing: Design.Spacing.small) {
                state
            }
            .padding(Design.Spacing.large)
            .frame(maxWidth: .infinity, minHeight: Self.minimumHeight, maxHeight: .infinity, alignment: .leading)
            .background(style.fill)
            .environment(\.colorScheme, style.scheme)
        }
        // Both halves take the height of the taller one.
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(RoundedRectangle(cornerRadius: Design.Radius.hero, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Design.Radius.hero, style: .continuous)
                .strokeBorder(.separator.opacity(0.5), lineWidth: 0.5))
    }

    /// Text on the inverse color uses the primary style only; size sets the hierarchy.
    @ViewBuilder
    private var state: some View {
        if let failure = model.lastFailure, !isRunning, !runState.isTransitional {
            FailureBanner(failure: failure, style: .leading) { model.dismissFailure() }
        } else {
            HStack(spacing: Design.Spacing.small) {
                Label(model.connectionTitle, systemImage: Design.statusSymbol(for: model.status))
                    .font(.title2.weight(.semibold))
                if model.status.paused {
                    StatusBadge(text: L(.transferPaused), color: .orange)
                }
                Spacer(minLength: 0)
                sessionTime
            }
            if isRunning {
                if !linkSummary.isEmpty {
                    Text(linkSummary).font(.callout)
                }
                ThroughputChart(model: model)
                    .padding(.top, Design.Spacing.tight)
            } else if let hint {
                Text(hint)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var hint: String? {
        if runState.isTransitional || model.isStartingSession { return nil }
        if model.devices.isEmpty { return L(.noRNDISDeviceDetected) }
        return L(model.autoConnectEnabled && model.autoConnectWaiting ? .autoConnectWaiting : .simpleReadyHint)
    }

    /// The link's own figures; the device's name is above the button.
    private var linkSummary: String {
        var parts: [String] = []
        if model.status.mtu > 0 { parts.append("MTU \(model.status.mtu)") }
        if model.status.linkSpeedMbps > 0 { parts.append("\(model.status.linkSpeedMbps) Mbps") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var sessionTime: some View {
        if isRunning, model.connectedDuration != nil {
            // Ticks on its own, so it never waits for a poll.
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Label(Format.duration(model.connectedDuration ?? 0), systemImage: "clock")
                    .font(.callout.monospacedDigit())
            }
        }
    }
}
