import AppKit
import SwiftUI
import TetherKitNextIPC
import TetherKitNextUIModel

/// The resident label in the menu bar: status icon + real-time rate.
///
/// The rate text is shown only while a session is running: "0K" when idle is just noise, and the icon already
/// makes the state clear. Digits are monospaced so a changing rate does not push the other menu bar items around.
struct MenuBarLabel: View {
    var model: AppModel
    @AppStorage(PreferenceKey.menuBarShowsSpeed) private var showsSpeed = true

    // Reads only the two derived values, never `status` or `throughput` (see AppModel.menuBarSymbol).
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: model.menuBarSymbol)
            if showsSpeed, let speed = model.menuBarSpeed {
                // Fully monospaced + fixed-width RateFormat: the status item keeps one width whatever the rate.
                Text(speed)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
            }
        }
    }
}

/// What a click on the menu bar item opens, and the everyday way to use the app: the device, one round power button
/// and the state in a contrasting block along the bottom. Everything else is in the main window.
///
/// The window can stay closed for good, so nothing here may be a dead end:
///   * several devices (the name becomes a picker),
///   * failures (plain-language headline + Dismiss) and errors of an operation while no window can show them,
///   * local devices without DHCP (one-click session-only address, or the network page when none can be suggested),
///   * auto-connect holding back because the Mac is already online,
///   * an unfinished setup, a pending app update or a background-component restart (they lead to the window),
///   * after an update, a one-line, dismissible support link (`SupportFooter`).
///
/// Follows the color rule in `Design`: the only hue is the green button while connected, plus the red symbol of a
/// failure.
struct MenuBarPanel: View {
    var model: AppModel
    @State private var isOpen = false

    static let width: CGFloat = 280
    static let controlsHeight: CGFloat = 214
    static let statusHeight: CGFloat = 158

    var body: some View {
        Group {
            // SwiftUI may keep the panel's tree after it closes; without this the hidden traffic line would be laid
            // out on every poll (AGENTS.md pitfall 52). The size stays the same, so opening does not resize it.
            if isOpen {
                MenuBarPanelContent(model: model)
                    // Messages come from a global table that SwiftUI cannot observe.
                    .id(model.languageRevision)
            } else {
                Color.clear.frame(height: Self.controlsHeight + Self.statusHeight)
            }
        }
        .frame(width: Self.width)
        // While the panel is open the app polls at the foreground pace (PollingPolicy).
        .onAppear {
            isOpen = true
            model.menuPanelDidAppear()
        }
        .onDisappear {
            isOpen = false
            model.menuPanelDidDisappear()
        }
    }
}

struct MenuBarPanelContent: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private var runState: RunState { model.status.runState }
    private var isRunning: Bool { runState == .running }
    private var needsSetup: Bool { !model.helperAvailability.isAvailable && !model.isRestartingHelper }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                header
                Spacer(minLength: 0)
                deviceName
                Spacer(minLength: 0)
                PowerButton(model: model, isEnabled: !needsSetup)
                Spacer(minLength: 0)
            }
            .padding(Design.Spacing.gutter)
            .frame(height: MenuBarPanel.controlsHeight)

            statusBlock
        }
        .onChange(of: statusTitle) { _, label in
            // VoiceOver users hear connect/disconnect/failure without moving focus.
            AccessibilityNotification.Announcement(label).post()
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: Design.Spacing.tight) {
            Text(verbatim: "TetherKitNext")
                .font(.callout.weight(.semibold))
            Spacer()
            iconButton("macwindow", L(.openMainWindow)) { openWindow() }
            iconButton("gearshape", L(.paneSettings), badge: needsAttention) { openWindow(.settings) }
            // The session belongs to the daemon, so quitting does not disconnect; the tooltip says so.
            iconButton("rectangle.portrait.and.arrow.right", L(.quit),
                       help: isRunning ? L(.quitTooltip) : nil) { NSApp.terminate(nil) }
        }
    }

    private var needsAttention: Bool {
        model.availableUpdate != nil || model.helperVersionMismatch != nil
    }

    private func iconButton(_ symbol: String, _ label: String, help: String? = nil, badge: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    if badge { Circle().fill(.red).frame(width: 7, height: 7) }
                }
        }
        .buttonStyle(.borderless)
        .help(help ?? label)
        .accessibilityLabel(label)
    }

    private func openWindow(_ pane: Pane? = nil) {
        dismiss()
        MainWindowController.shared?.present(pane)
    }

    // MARK: Device

    @ViewBuilder
    private var deviceName: some View {
        if isRunning || runState.isTransitional {
            chip(title: connectedDeviceName)
        } else if model.devices.isEmpty {
            plugInIllustration
        } else if model.devices.count == 1, let device = model.devices.first {
            chip(title: device.displayName)
        } else {
            devicePicker
        }
    }

    /// Mac, cable, phone: what to do, drawn instead of a "No device" label.
    private var plugInIllustration: some View {
        HStack(spacing: Design.Spacing.small) {
            Image(systemName: "laptopcomputer")
            Image(systemName: "cable.connector.horizontal")
            Image(systemName: "iphone")
        }
        .font(.system(size: 18, weight: .light))
        .foregroundStyle(.secondary)
        .accessibilityElement()
        .accessibilityLabel(L(.simpleNoDevice))
    }

    /// Same name as the "ready" chip shows (`DeviceDescriptor.displayName`).
    /// The session's own description is only the model ("Pixel 8"), so it is
    /// a fallback, with the vendor put back in front.
    private var connectedDeviceName: String {
        if let name = model.selectedDevice?.displayName, !name.isEmpty { return name }
        let combined = [model.status.vendorDescription, model.status.deviceDescription]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return combined.isEmpty ? L(.usbDeviceSectionTitle) : combined
    }

    /// The device's name only; its state is the status panel's job.
    private func chip(title: String) -> some View {
        HStack(spacing: Design.Spacing.tight) {
            Image(systemName: "iphone")
            Text(title).fontWeight(.medium).lineLimit(1)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }

    /// Several devices: the same chip as for one device, plus a
    /// small menu button to switch. A menu's own label shows only plain text on
    /// macOS, so the chip is not put inside the menu.
    private var devicePicker: some View {
        HStack(spacing: Design.Spacing.tight) {
            chip(title: model.selectedDevice?.displayName ?? L(.simpleChooseDevice))
            Menu {
                Picker(L(.simpleChooseDevice), selection: $model.selectedDeviceID) {
                    ForEach(model.devices) { device in
                        Text(device.displayName).tag(Optional(device.id))
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "chevron.up.chevron.down")
                    .font(.callout.weight(.semibold))
                    .frame(minWidth: 28, minHeight: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(L(.simpleChooseDevice))
            .accessibilityLabel(L(.simpleChooseDevice))
        }
    }

    // MARK: Status

    /// The state, in the inverse of the panel's color (`Design.inverse`), the same in every state: the words and the
    /// button say what is going on, not the hue. Text in it uses the primary style only; size sets the hierarchy.
    private var statusBlock: some View {
        let style = Design.inverse(colorScheme)
        return VStack(spacing: Design.Spacing.small) {
            statusContent
        }
        .padding(.horizontal, Design.Spacing.medium)
        .padding(.vertical, Design.Spacing.gutter)
        .frame(maxWidth: .infinity, minHeight: MenuBarPanel.statusHeight)
        .fixedSize(horizontal: false, vertical: true)
        // Square on top; the panel itself rounds the bottom corners.
        .background { Rectangle().fill(style.fill).ignoresSafeArea(edges: .bottom) }
        .environment(\.colorScheme, style.scheme)
    }

    @ViewBuilder
    private var statusContent: some View {
        if needsSetup {
            hint(L(.panelNeedsSetup))
            Button(L(.openMainWindow)) { openWindow() }
        } else if let message = model.alertMessage, !model.showsWindowContent {
            // The main window shows these as alerts; closed, it cannot.
            ScrollView { hint(message) }
                .frame(maxHeight: 90)
            Button(L(.dismiss)) { model.alertMessage = nil }
        } else if let failure = model.lastFailure, !isRunning, !runState.isTransitional {
            FailureBanner(failure: failure, style: .centered) { model.dismissFailure() }
        } else {
            Label(statusTitle, systemImage: Design.statusSymbol(for: model.status))
                .font(.headline)
                .accessibilityElement(children: .combine)

            if isRunning {
                // With an address hint below, only the speeds fit.
                LiveTrafficCard(model: model, compact: showsAddressHint)
            } else if model.devices.isEmpty, !runState.isTransitional {
                hint(L(.simpleNoDeviceHint))
            } else if isReady, !(model.autoConnectEnabled && model.autoConnectWaiting) {
                hint(L(.simpleReadyHint))
            }
            linkHint
            if !isRunning { SupportFooter(model: model) }
        }
    }

    /// A device is plugged in and nothing is connected or in progress.
    private var isReady: Bool {
        !model.devices.isEmpty && !isRunning && !runState.isTransitional && !model.isStartingSession
    }

    private var statusTitle: String {
        isReady ? L(.simpleDeviceReady) : model.statusLabel
    }

    private var showsAddressHint: Bool {
        switch model.linkAssessment {
        case .waitingForAddress, .noAddress: return true
        case .notConnected, .notConfigured, .internet, .localLink: return false
        }
    }

    /// One line for the cases the panel must not leave unexplained.
    @ViewBuilder
    private var linkHint: some View {
        if isRunning {
            switch model.linkAssessment {
            case .waitingForAddress:
                hint(L(.linkWaitingTitle))
            case .noAddress(_, let suggestion?):
                VStack(spacing: Design.Spacing.tight) {
                    hint(L(.simpleNoAddressHint))
                    Button(L(.simpleUseAddress, suggestion)) {
                        Task { await model.useSessionOnlyAddress(suggestion) }
                    }
                    .controlSize(.small)
                    .disabled(model.isBusy)
                }
            case .noAddress(_, nil):
                VStack(spacing: Design.Spacing.tight) {
                    hint(L(.simpleNeedsAddress))
                    Button(L(.simpleOpenNetworkSettings)) {
                        openWindow(.network)
                    }
                    .controlSize(.small)
                }
            case .notConnected, .notConfigured, .internet, .localLink:
                EmptyView()
            }
        } else if model.autoConnectEnabled, model.autoConnectWaiting {
            hint(L(.autoConnectWaiting))
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The big round button. Shape, icon and label change with the state, so it
/// does not rely on color alone.
private struct PowerButton: View {
    var model: AppModel
    /// False until the background component is set up.
    var isEnabled = true
    @Environment(\.colorScheme) private var colorScheme

    private static let diameter: CGFloat = 112

    /// "Connecting…" / "Disconnecting…" while a transition is in flight; nil
    /// otherwise. A start request runs a moment before the session reports
    /// `.starting` (`isStartingSession`); other busy work (restarting the
    /// background component, applying the network setup) keeps the normal label.
    private var workingLabel: L10nKey? {
        switch model.status.runState {
        case .stopping: return .powerDisconnecting
        case .starting: return .powerConnecting
        case .running: return nil
        case .idle, .stopped, .failed: return model.isStartingSession ? .powerConnecting : nil
        }
    }

    var body: some View {
        let state = model.status.runState
        let isRunning = state == .running
        let working = workingLabel
        let isWorking = working != nil
        let canStart = isEnabled && !model.devices.isEmpty
        let inverse = Design.inverse(colorScheme)
        let label: L10nKey = working ?? (isRunning ? .disconnect : .connect)

        Button {
            // Not `.disabled`: that dims the label, and "Connecting…" must stay readable.
            guard !isWorking, !model.isBusy else { return }
            Task {
                if isRunning {
                    await model.stopSession()
                } else {
                    await model.startSession()
                }
            }
        } label: {
            ZStack {
                // Solid when it can be pressed, an outline while working or with nothing to connect.
                Circle()
                    .fill(isWorking ? Color.clear : isRunning ? Design.connectedGreen
                          : canStart ? inverse.fill : Color.clear)
                Circle()
                    .strokeBorder(Color.primary.opacity(isWorking ? 0.3 : isRunning || canStart ? 0 : 0.5),
                                  lineWidth: 2)
                if isWorking {
                    PulsingRing(diameter: Self.diameter)
                }
                VStack(spacing: 4) {
                    Image(systemName: "power")
                        .font(.system(size: 34, weight: .semibold))
                    Text(L(label))
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, Design.Spacing.small)
                }
                .foregroundStyle(isWorking ? Color.primary : isRunning ? Color.white
                                 : canStart ? inverse.content : Color.primary)
            }
            .frame(width: Self.diameter, height: Self.diameter)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(!isRunning && !canStart ? 0.45 : 1)
        .disabled(!isRunning && !canStart)
        .animation(.smooth(duration: 0.3), value: isRunning)
        .animation(.smooth(duration: 0.3), value: isWorking)
        .keyboardShortcut(.return, modifiers: .command)
        .help(!isRunning && !canStart ? L(.connectDisabledHint) : "")
        .accessibilityLabel(L(.powerButtonLabel))
        .accessibilityValue(model.statusLabel)
        .accessibilityHint(L(isRunning ? .disconnect : .connect))
    }
}

/// An expanding ring while connecting or disconnecting; a still one with Reduce Motion.
private struct PulsingRing: View {
    let diameter: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .stroke(Color.primary, lineWidth: 3)
            .phaseAnimator(reduceMotion ? [false] : [false, true]) { ring, expanded in
                ring
                    .scaleEffect(expanded ? 1.16 : 1)
                    .opacity(expanded ? 0 : 1)
            } animation: { expanded in
                expanded ? .easeOut(duration: 1.1) : .linear(duration: 0.01)
            }
            .frame(width: diameter, height: diameter)
    }
}

/// While connected: both speeds, the last minute of traffic and how long the session has been up.
private struct LiveTrafficCard: View {
    var model: AppModel
    var compact = false

    var body: some View {
        VStack(spacing: Design.Spacing.tight) {
            HStack {
                speed(model.throughput.receiveBitsPerSecond, symbol: "arrow.down", tint: .primary,
                      caption: L(.downstreamShort))
                Spacer(minLength: Design.Spacing.small)
                speed(model.throughput.transmitBitsPerSecond, symbol: "arrow.up", tint: .primary,
                      caption: L(.upstreamShort))
            }
            if !compact {
                TrafficSparkline(samples: model.throughputHistory)
                    .frame(height: 30)
            }
            if !compact, model.connectedDuration != nil {
                // Ticks on its own: between polls nothing else redraws the card.
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Label(Format.duration(model.connectedDuration ?? 0), systemImage: "clock")
                        .font(.caption.monospacedDigit())
                        .accessibilityLabel(L(.statusConnected) + " " + Format.duration(model.connectedDuration ?? 0))
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func speed(_ bitsPerSecond: Double, symbol: String, tint: Color, caption: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
            Text(Format.bitrate(bitsPerSecond))
                .font(.callout.weight(.medium).monospacedDigit())
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption + " " + Format.bitrate(bitsPerSecond))
    }
}

/// The last minute of traffic as two small area lines (down in the text color, up dimmer, so they read on the
/// status panel), scaled to the busiest sample.
private struct TrafficSparkline: View {
    let samples: [ThroughputSample]

    var body: some View {
        GeometryReader { geometry in
            let down = samples.map(\.receiveBitsPerSecond)
            let up = samples.map(\.transmitBitsPerSecond)
            let peak = max(down.max() ?? 0, up.max() ?? 0, 1)
            ZStack {
                area(down, peak: peak, in: geometry.size, color: .primary)
                area(up, peak: peak, in: geometry.size, color: .primary.opacity(0.5))
            }
        }
        .accessibilityHidden(true)
    }

    private func points(_ values: [Double], peak: Double, in size: CGSize) -> [CGPoint] {
        let step = size.width / CGFloat(max(values.count - 1, 1))
        return values.enumerated().map { index, value in
            CGPoint(x: CGFloat(index) * step, y: size.height * (1 - CGFloat(value / peak)))
        }
    }

    @ViewBuilder
    private func area(_ values: [Double], peak: Double, in size: CGSize, color: Color) -> some View {
        let line = points(values, peak: peak, in: size)
        if let first = line.first, let last = line.last, line.count > 1 {
            Path { path in
                path.move(to: CGPoint(x: first.x, y: size.height))
                line.forEach { path.addLine(to: $0) }
                path.addLine(to: CGPoint(x: last.x, y: size.height))
                path.closeSubpath()
            }
            .fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0.02)],
                                 startPoint: .top, endPoint: .bottom))
            Path { path in
                path.move(to: first)
                line.dropFirst().forEach { path.addLine(to: $0) }
            }
            .stroke(color.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        } else {
            // Before the second sample: a flat baseline instead of an empty box.
            Path { path in
                path.move(to: CGPoint(x: 0, y: size.height))
                path.addLine(to: CGPoint(x: size.width, y: size.height))
            }
            .stroke(color.opacity(0.3), lineWidth: 1)
        }
    }
}
