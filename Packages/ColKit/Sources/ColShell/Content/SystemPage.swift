import ColCore
import SwiftUI

/// The Mac at a glance. Sampling runs only while this page is visible.
struct SystemPage: View {
    let stats: SystemStatsModel

    var body: some View {
        // Five cards share the width once the graphics processor joins them: a little tighter.
        let tight = stats.gpu != nil
        HStack(spacing: tight ? 8 : 10) {
            Gauge(
                title: Text("Processor", bundle: .module),
                fraction: stats.cpu,
                value: stats.cpu.formatted(.percent.precision(.fractionLength(0))),
                detail: nil,
                tint: Theme.accent,
                history: stats.cpuHistory,
                tight: tight
            )
            if let gpu = stats.gpu {
                Gauge(
                    title: Text("Graphics", bundle: .module),
                    fraction: gpu,
                    value: gpu.formatted(.percent.precision(.fractionLength(0))),
                    detail: nil,
                    tint: RGBA.orange.color,
                    history: stats.gpuHistory,
                    tight: tight
                )
            }
            Gauge(
                title: Text("Memory", bundle: .module),
                fraction: stats.memoryTotal > 0 ? stats.memoryUsed / stats.memoryTotal : 0,
                value: SystemMath.formatMemory(stats.memoryUsed),
                detail: String(localized: "of \(SystemMath.formatMemory(stats.memoryTotal))", bundle: .module),
                tint: RGBA.purple.color,
                history: nil,
                tight: tight
            )
            Gauge(
                title: Text("Disk", bundle: .module),
                fraction: stats.diskTotal > 0 ? 1 - stats.diskFree / stats.diskTotal : 0,
                value: SystemMath.formatBytes(stats.diskFree),
                detail: String(localized: "free", bundle: .module),
                tint: RGBA.blue.color,
                history: nil,
                tight: tight
            )
            // The same grammar as the gauges: its name on top, then the rates where their figures stand.
            VStack(alignment: .leading, spacing: 6) {
                GaugeTitle(title: Text("Network", bundle: .module), tight: tight)
                VStack(alignment: .leading, spacing: 5) {
                    Label(SystemMath.formatRate(stats.download), systemImage: "arrow.down")
                        .foregroundStyle(.white)
                        .labelStyle(NetworkRateStyle(tight: tight))
                    Label(SystemMath.formatRate(stats.upload), systemImage: "arrow.up")
                        .foregroundStyle(Theme.secondaryText)
                        .labelStyle(NetworkRateStyle(tight: tight))
                }
                .font(.system(size: tight ? 12 : 13, weight: .semibold, design: .rounded).monospacedDigit())
                Spacer(minLength: 0)
            }
            .padding(.horizontal, tight ? 8 : 12)
            .padding(.vertical, tight ? 10 : 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.fill))
        }
        .onAppear { stats.startWatching() }
        .onDisappear { stats.stopWatching() }
    }
}

/// A rate on one line: beside the graphics processor's card, the arrow sits closer and the figure may shrink a little.
private struct NetworkRateStyle: LabelStyle {
    let tight: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: tight ? 3 : 6) {
            configuration.icon
            configuration.title
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }
}

private struct Gauge: View {
    let title: Text
    let fraction: Double
    let value: String
    let detail: String?
    let tint: Color
    let history: [Double]?
    var tight = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GaugeTitle(title: title, tight: tight)
            Text(value)
                .font(.system(size: tight ? 15.5 : 17, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(.white)
                // No rolling digits: the figures change every second, and each roll blurs every digit on the processor.
                .frame(height: 20, alignment: .leading)
            if let detail {
                Text(detail)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
            }
            Spacer(minLength: 0)
            if let history, history.count > 1 {
                Sparkline(values: history, tint: tint).frame(height: 18)
            } else {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(tint).frame(width: max(4, geometry.size.width * min(max(fraction, 0), 1)))
                    }
                }
                .frame(height: 5)
                .animation(.spring(duration: 0.5, bounce: 0), value: fraction)
            }
        }
        .padding(.horizontal, tight ? 8 : 12)
        .padding(.vertical, tight ? 10 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.fill))
    }
}

/// A card's name: one line of fixed height, so a long word that shrinks to fit never lifts the figure below it out of
/// line with its neighbours'.
private struct GaugeTitle: View {
    let title: Text
    let tight: Bool

    var body: some View {
        title
            .font(.system(size: tight ? 10.5 : 11, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(height: 14, alignment: .leading)
    }
}

private struct Sparkline: View {
    let values: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            let points = values.enumerated().map { index, value in
                CGPoint(
                    x: geometry.size.width * CGFloat(index) / CGFloat(max(values.count - 1, 1)),
                    y: geometry.size.height * (1 - CGFloat(min(max(value, 0), 1)))
                )
            }
            ZStack {
                Path { path in
                    path.addLines(points)
                    path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height))
                    path.addLine(to: CGPoint(x: 0, y: geometry.size.height))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { path in path.addLines(points) }
                    .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                if let last = points.last {
                    Circle().fill(tint).frame(width: 4, height: 4).position(last)
                }
            }
        }
    }
}
