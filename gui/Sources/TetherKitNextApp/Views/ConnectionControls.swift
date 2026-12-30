import SwiftUI
import TetherKitNextIPC
import TetherKitNextUIModel

// What the menu bar panel and the window's overview share, so both read as one app: which device, the round button,
// and the words for the state.

extension AppModel {
    /// A device is plugged in and nothing is connected or in progress.
    var isReadyToConnect: Bool {
        !devices.isEmpty && status.runState != .running && !status.runState.isTransitional && !isStartingSession
    }

    var connectionTitle: String {
        isReadyToConnect ? L(.simpleDeviceReady) : statusLabel
    }
}

/// The device's name, a picker when there are several, or what to plug in when there is none.
struct DeviceNameLabel: View {
    @Bindable var model: AppModel

    var body: some View {
        if model.status.runState == .running || model.status.runState.isTransitional {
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
}

/// The big round button. Shape, icon and label change with the state, so it
/// does not rely on color alone.
struct PowerButton: View {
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
