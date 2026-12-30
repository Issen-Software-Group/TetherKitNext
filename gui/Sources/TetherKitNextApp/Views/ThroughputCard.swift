import Charts
import SwiftUI
import TetherKitNextIPC

/// The session's totals. The live rates and their chart are in the status card (`ThroughputChart`).
///
/// Shown only while a session runs. Frame rates and frame counts only help diagnose a problem, so they are behind
/// "Details"; drops always show, because they are the problem.
struct ThroughputCard: View {
    @Bindable var model: AppModel
    @State private var showsDetails = false

    var body: some View {
        Card(title: L(.throughputSectionTitle), systemImage: "chart.line.uptrend.xyaxis") {
            VStack(alignment: .leading, spacing: Design.Spacing.medium) {
                totalsRow
                if hasDrops {
                    dropHint
                }
                DisclosureGroup(L(.detailsLabel), isExpanded: $showsDetails) {
                    frameRow
                        .padding(.top, Design.Spacing.small)
                }
                .font(.callout)
            }
        }
    }

    private var totalsRow: some View {
        HStack(spacing: Design.Spacing.medium) {
            MetricTile(caption: L(.totalDownstream), value: Format.bytes(model.status.rxBytes))
            MetricTile(caption: L(.totalUpstream), value: Format.bytes(model.status.txBytes))
        }
    }

    private var frameRow: some View {
        HStack(spacing: Design.Spacing.medium) {
            MetricTile(caption: L(.throughputDownstreamFPS),
                       value: "\(Format.packetsPerSecond(model.throughput.receivePacketsPerSecond)) pps")
            MetricTile(caption: L(.throughputUpstreamFPS),
                       value: "\(Format.packetsPerSecond(model.throughput.transmitPacketsPerSecond)) pps")
            MetricTile(caption: L(.downstreamFrames), value: Format.count(model.status.rxFrames))
            MetricTile(caption: L(.upstreamFrames), value: Format.count(model.status.txFrames))
        }
    }

    private var hasDrops: Bool {
        model.status.rxDropped > 0 || model.status.txDropped > 0
            || model.status.linkKernelDrops > 0 || model.status.txBackpressure > 0
    }

    /// Packet loss hint.
    ///
    /// The four numbers are listed separately rather than merged into one "loss rate" because they point to
    /// different bottlenecks: queue full means the downstream cannot write fast enough, kernel drops mean we read
    /// too slowly, and backpressure means the USB side cannot send. Merged, one could not tell which to tune.
    private var dropHint: some View {
        HStack(spacing: Design.Spacing.medium) {
            MetricTile(caption: L(.downstreamDropped), value: Format.count(model.status.rxDropped), tint: .orange)
            MetricTile(caption: L(.upstreamDropped), value: Format.count(model.status.txDropped), tint: .orange)
            MetricTile(caption: L(.kernelDrops), value: Format.count(model.status.linkKernelDrops), tint: .orange)
            MetricTile(caption: L(.transmitBackpressure), value: Format.count(model.status.txBackpressure),
                       tint: .orange)
        }
    }
}

/// The live rates and the last minute of traffic, for the status card: drawn in the text color like the menu bar
/// panel's, so it reads on the inverse background.
///
/// Only rates, not cumulative amounts: a cumulative curve rises monotonically forever and reveals nothing, while a
/// rate shows stalls, jitter and rate limiting at a glance.
struct ThroughputChart: View {
    var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.small) {
            HStack(spacing: Design.Spacing.large) {
                rate(model.throughput.receiveBitsPerSecond, symbol: "arrow.down", caption: L(.downstreamShort))
                rate(model.throughput.transmitBitsPerSecond, symbol: "arrow.up", caption: L(.upstreamShort))
            }
            chart
        }
    }

    private func rate(_ bitsPerSecond: Double, symbol: String, caption: String) -> some View {
        Label(Format.bitrate(bitsPerSecond), systemImage: symbol)
            .font(.title3.weight(.medium).monospacedDigit())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(caption + " " + Format.bitrate(bitsPerSecond))
    }

    @ViewBuilder
    private var chart: some View {
        if !model.throughputHistory.isEmpty {
            Chart {
                ForEach(model.throughputHistory) { sample in
                    AreaMark(x: .value(L(.chartTime), sample.timestamp),
                             y: .value(L(.chartRate), sample.receiveBitsPerSecond))
                        .foregroundStyle(
                            .linearGradient(colors: [.primary.opacity(0.28), .primary.opacity(0.02)],
                                            startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)

                    LineMark(x: .value(L(.chartTime), sample.timestamp),
                             y: .value(L(.chartRate), sample.receiveBitsPerSecond),
                             series: .value(L(.chartDirection), L(.downstreamShort)))
                        .foregroundStyle(Color.primary)
                        .interpolationMethod(.monotone)

                    LineMark(x: .value(L(.chartTime), sample.timestamp),
                             y: .value(L(.chartRate), sample.transmitBitsPerSecond),
                             series: .value(L(.chartDirection), L(.upstreamShort)))
                        .foregroundStyle(Color.primary.opacity(0.5))
                        .interpolationMethod(.monotone)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(Color.primary.opacity(0.15))
                    AxisValueLabel {
                        if let bits = value.as(Double.self) {
                            Text(Format.bitrate(bits)).font(.caption2).foregroundStyle(Color.primary)
                        }
                    }
                }
            }
            // The horizontal axis draws no ticks: this is a rolling "last 60 seconds" curve, so specific moments are
            // meaningless, and ticks would only take plotting area that is not tall to begin with.
            .chartXAxis(.hidden)
            // A new sample arrives every 500 ms; never interpolate the curve between them (an inherited animation
            // would re-run it on every poll).
            .animation(nil, value: model.throughputHistory)
            .frame(height: 120)
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: Design.Radius.control)
            .fill(.quaternary.opacity(0.35))
            .frame(height: 120)
            .overlay(
                Text(L(.throughputCollecting))
                    .font(.callout))
    }
}
