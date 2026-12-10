import ColCore
import SwiftUI

/// The Mac's battery: the level and what the battery is doing, its last day as a line with the charges in green, and
/// the charge limit macOS applies, set in one click. Health and the adapter are read when the widget shows; nothing
/// is sampled while it is on screen.
struct BatteryWidget: View {
    let battery: BatteryCareModel
    let power: PowerMonitor
    let width: WidgetWidth

    var body: some View {
        Group {
            if let state = power.state {
                if width == .full {
                    HStack(spacing: 10) {
                        LevelCard(state: state, battery: battery, wide: true)
                            .frame(width: 118)
                        DayCard(battery: battery, state: state)
                        if !battery.choices.isEmpty {
                            LimitCard(battery: battery)
                                .frame(width: 150)
                        }
                    }
                } else {
                    LevelCard(state: state, battery: battery, wide: false)
                }
            } else {
                VStack(spacing: 5) {
                    Image(systemName: "powerplug.fill")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                    Text("No battery", bundle: .module)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { battery.refreshDetails() }
    }
}

// MARK: Level

/// The ring, the figure, and one line on what the battery does now; on half a page, the limit too.
private struct LevelCard: View {
    let state: PowerMonitor.State
    let battery: BatteryCareModel
    let wide: Bool

    var body: some View {
        let content = HStack(spacing: 12) {
            ring(showsFigure: true)
            VStack(alignment: .leading, spacing: 3) {
                status
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    detail
                        .font(Theme.Font.figure)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
                if !wide, battery.limitIsOn, let limit = battery.limit {
                    Label {
                        Text("Limit \(Self.percent(limit))", bundle: .module)
                    } icon: {
                        Image(systemName: "powerplug.fill")
                    }
                    .font(Theme.Font.figure)
                    .foregroundStyle(RGBA.green.color)
                    .labelStyle(TightLabel())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        Group {
            if wide {
                VStack(alignment: .leading, spacing: 8) {
                    // The ring and, beside it rather than squeezed inside, the figure: as the Batteries widget shows it.
                    HStack(spacing: 8) {
                        ring(showsFigure: false)
                        Text(state.level, format: .percent.precision(.fractionLength(0)))
                            .font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .contentTransition(.numericText())
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        status
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .fixedSize(horizontal: false, vertical: true)
                        if let detail {
                            detail
                                .font(Theme.Font.figure)
                                .foregroundStyle(Theme.secondaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.fill))
    }

    private var tint: Color {
        if state.isCharging || battery.isHeld(state) { return RGBA.green.color }
        return state.level <= 0.2 ? RGBA.red.color : .white
    }

    /// Diameter of the ring, and how thick it is.
    private static let ringSize: CGFloat = 46
    private static let ringWidth: CGFloat = 5

    /// The level around a circle. With the figure inside on half a page; on a full page the figure stands beside it and
    /// the ring holds what powers the Mac.
    private func ring(showsFigure: Bool) -> some View {
        ZStack {
            Circle().inset(by: 2.5).stroke(Color.white.opacity(0.12), lineWidth: 5)
            Circle()
                .inset(by: 2.5)
                .trim(from: 0, to: max(0.02, state.level))
                .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            // The limit, as a small notch on the ring.
            if battery.limitIsOn, let limit = battery.limit {
                // A cut in the ring, in the card's own dark, no taller than the ring is thick: a mark of the ring's,
                // never read as a sign beside the figure.
                Capsule()
                    .fill(Color.black.opacity(0.85))
                    .frame(width: 2.5, height: 7)
                    .offset(y: -(Self.ringSize / 2 - Self.ringWidth / 2))
                    .rotationEffect(.degrees(Double(limit) / 100 * 360))
            }
            if showsFigure {
                VStack(spacing: -1) {
                    // Inside the ring with air around it, "100%" included.
                    Text(state.level, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: 29)
                        .contentTransition(.numericText())
                    if state.onAdapter {
                        Image(systemName: state.isCharging ? "bolt.fill" : "powerplug.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(tint)
                    }
                }
            } else {
                Image(systemName: state.isCharging ? "bolt.fill" : (state.onAdapter ? "powerplug.fill" : "laptopcomputer"))
                    .font(.system(size: state.onAdapter ? 15 : 14, weight: .semibold))
                    .foregroundStyle(state.onAdapter ? tint : Theme.secondaryText)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .frame(width: Self.ringSize, height: Self.ringSize)
        .animation(.spring(duration: 0.5, bounce: 0), value: state.level)
    }

    /// What the battery does: charging, held at the limit by the adapter, or running the Mac.
    private var status: Text {
        if battery.isHeld(state) {
            if battery.limitIsOn, let limit = battery.limit, state.level < Double(limit + 3) / 100 {
                return Text("Held at \(Self.percent(limit))", bundle: .module)
            }
            return Text("On power adapter", bundle: .module)
        }
        if state.isCharging {
            return battery.chargingToFull ? Text("Charging to full", bundle: .module) : Text("Charging", bundle: .module)
        }
        return Text("On battery", bundle: .module)
    }

    /// Time to full or to empty when macOS knows it, else the health.
    private var detail: Text? {
        if let minutes = battery.minutesLeft, !battery.isHeld(state) {
            let time = Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
            return state.isCharging ? Text("\(time) to full", bundle: .module) : Text("\(time) left", bundle: .module)
        }
        if let capacity = battery.health.capacity {
            return Text("Health \(capacity.formatted(.percent.precision(.fractionLength(0))))", bundle: .module)
        }
        return nil
    }

    static func percent(_ value: Int) -> String {
        (Double(value) / 100).formatted(.percent.precision(.fractionLength(0)))
    }
}

/// An icon and a label with little space between them.
private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

// MARK: Last day

/// The last 24 hours: the level as a line, charges shaded green, the limit as a dashed line, and what the day used
/// and charged; the first piece of advice, if any, in place of the title.
private struct DayCard: View {
    let battery: BatteryCareModel
    let state: PowerMonitor.State

    var body: some View {
        let now = Date()
        let start = now.addingTimeInterval(-24 * 3600)
        let summary = battery.history.summary(since: start, now: now)
        VStack(alignment: .leading, spacing: 6) {
            // Advice comes first and takes the whole line; otherwise the title and what the day used and charged.
            HStack(spacing: 6) {
                if let advice = battery.advice.first {
                    AdviceLine(advice: advice)
                } else {
                    // The card is narrow, the more so on the Small island: the hours alone when the whole title
                    // does not fit beside the figures, rather than a title cut short.
                    ViewThatFits(in: .horizontal) {
                        Text("Last 24 hours", bundle: .module).lineLimit(1)
                        Text(Self.hours).lineLimit(1)
                    }
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.secondaryText)
                    Spacer(minLength: 4)
                    HStack(spacing: 6) {
                        Label(Self.points(summary.used), systemImage: "arrow.down")
                            .foregroundStyle(Theme.secondaryText)
                        Label(Self.points(summary.charged), systemImage: "arrow.up")
                            .foregroundStyle(RGBA.green.color)
                    }
                    .labelStyle(TightLabel())
                    .font(Theme.Font.figure)
                    .lineLimit(1)
                    .fixedSize()
                }
            }
            DayChart(
                samples: battery.history.samples(since: start),
                sessions: battery.history.sessions(since: start, now: now),
                start: start,
                now: now,
                limit: battery.limitIsOn ? battery.limit : nil
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.fill))
    }

    /// "24h", "24 h" or "24時間": the short title, in the Mac's own language.
    static let hours = Measurement(value: 24, unit: UnitDuration.hours).formatted(.measurement(width: .narrow))

    /// Percentage points: a day can use more than 100 %.
    static func points(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }
}

/// One piece of advice, short enough for the card's title line; the settings say more.
private struct AdviceLine: View {
    let advice: BatteryAdvice

    var body: some View {
        Label {
            // The Small island's card is narrow: the short words when the whole line does not fit.
            ViewThatFits(in: .horizontal) {
                text.lineLimit(1)
                short.lineLimit(1).minimumScaleFactor(0.8)
            }
        } icon: {
            Image(systemName: symbol)
        }
        .labelStyle(TightLabel())
        .font(Theme.Font.caption)
        .foregroundStyle(RGBA.orange.color)
    }

    private var symbol: String {
        switch advice {
        case .setLimit: "powerplug.fill"
        case .hot: "thermometer.high"
        case .weakCharger: "bolt.trianglebadge.exclamationmark.fill"
        }
    }

    private var text: Text {
        switch advice {
        case .setLimit:
            Text("Plugged in all day: set a limit", bundle: .module)
        case .hot(let celsius):
            Text("Battery warm, \(Measurement(value: celsius, unit: UnitTemperature.celsius).formatted(.measurement(width: .narrow, numberFormatStyle: .number.precision(.fractionLength(0)))))", bundle: .module)
        case .weakCharger(let watts?):
            Text("Slow charger, \(watts) W", bundle: .module)
        case .weakCharger(nil):
            Text("The charger cannot keep up", bundle: .module)
        }
    }

    private var short: Text {
        switch advice {
        case .setLimit: Text("Set a limit", bundle: .module)
        case .hot: Text("Battery warm", bundle: .module)
        case .weakCharger: Text("Slow charger", bundle: .module)
        }
    }
}

/// The level over the window as a line over a soft fill, with the charging stretches shaded.
private struct DayChart: View {
    let samples: [BatterySample]
    let sessions: [BatterySession]
    let start: Date
    let now: Date
    let limit: Int?

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let span = now.timeIntervalSince(start)
            let x = { (date: Date) -> CGFloat in size.width * CGFloat(min(max(date.timeIntervalSince(start) / span, 0), 1)) }
            let y = { (level: Double) -> CGFloat in size.height * (1 - CGFloat(min(max(level, 0), 1))) }
            let points = linePoints(x: x, y: y)
            // Twenty minutes of readings before a line is worth drawing.
            let ready = points.count > 1 && samples.first.map { now.timeIntervalSince($0.time) >= 20 * 60 } == true
            ZStack(alignment: .topLeading) {
                // Quarter lines, faint, so the eye finds 25, 50 and 75 %.
                Path { path in
                    for level in [0.25, 0.5, 0.75] {
                        path.move(to: CGPoint(x: 0, y: y(level)))
                        path.addLine(to: CGPoint(x: size.width, y: y(level)))
                    }
                }
                .stroke(Color.white.opacity(ready ? 0.06 : 0), lineWidth: 1)
                ForEach(Array(sessions.enumerated()), id: \.offset) { _, session in
                    if ready, session.phase == .charging {
                        Rectangle()
                            .fill(RGBA.green.color.opacity(0.14))
                            .frame(width: max(1, x(session.end) - x(session.start)), height: size.height)
                            .offset(x: x(session.start))
                    }
                }
                if let limit {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y(Double(limit) / 100)))
                        path.addLine(to: CGPoint(x: size.width, y: y(Double(limit) / 100)))
                    }
                    .stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                if ready {
                    Path { path in
                        path.addLines(points)
                        path.addLine(to: CGPoint(x: points.last!.x, y: size.height))
                        path.addLine(to: CGPoint(x: points.first!.x, y: size.height))
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0)], startPoint: .top, endPoint: .bottom))
                    Path { path in path.addLines(points) }
                        .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    if let last = points.last {
                        Circle().fill(.white).frame(width: 5, height: 5).position(last)
                    }
                } else {
                    // The first minutes: nothing worth a line yet.
                    Text("Col starts drawing your battery now.", bundle: .module)
                        .font(Theme.Font.figure)
                        .foregroundStyle(Theme.tertiaryText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    /// One point per reading inside the window, the line starting at the window's edge and ending now.
    private func linePoints(x: (Date) -> CGFloat, y: (Double) -> CGFloat) -> [CGPoint] {
        guard let last = samples.last else { return [] }
        var points = samples.map { CGPoint(x: x($0.time), y: y($0.level)) }
        points.append(CGPoint(x: x(now), y: y(last.level)))
        // Readings before the window all sit at its left edge: keep only the last of them.
        while points.count > 2, points[1].x <= 0 { points.removeFirst() }
        return points
    }
}

// MARK: Limit

/// The charge limit macOS applies: the value, a choice of the values it offers, and a one-off full charge.
private struct LimitCard: View {
    let battery: BatteryCareModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Charge limit", bundle: .module)
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.secondaryText)
            Group {
                if battery.limitIsOn, let limit = battery.limit {
                    Text(LevelCard.percent(limit))
                } else {
                    Text("No limit", bundle: .module)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .contentTransition(.numericText())
            // One segmented track, as macOS draws a choice of a few values: big enough to hit without aiming.
            HStack(spacing: 0) {
                ForEach(battery.choices, id: \.self) { choice in
                    let selected = (battery.limit ?? 100) == choice
                    Button { battery.setLimit(choice) } label: {
                        // 100 is no limit: the figure reads the same in every language and fits the segment.
                        Text(verbatim: "\(choice)")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(selected ? .black : .white.opacity(0.75))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity, minHeight: 24)
                            .background {
                                if selected { Capsule().fill(Color.white).padding(2) }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .background(Capsule().fill(Color.white.opacity(0.1)))
            Spacer(minLength: 0)
            if battery.limitIsOn {
                Button { battery.chargeToFullOnce() } label: {
                    Group {
                        if battery.chargingToFull {
                            Text("Charging to full", bundle: .module)
                        } else {
                            Text("Charge to Full", bundle: .module)
                        }
                    }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(battery.chargingToFull ? RGBA.green.color : Theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .buttonStyle(PressableStyle())
                .disabled(battery.chargingToFull)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.fill))
        .animation(.easeOut(duration: 0.2), value: battery.limit)
    }
}
