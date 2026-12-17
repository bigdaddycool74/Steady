import Charts
import SwiftUI

struct TrendsView: View {
    @EnvironmentObject private var store: SteadyStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var inspectedPointID: String?

    var body: some View {
        let palette = SteadyPalette(colorScheme: colorScheme)
        let summary = store.trendSummary
        let accent = store.accentTheme

        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 12) {
                headerRow(palette: palette)

                rangeSelector(palette: palette)

                summaryCard(palette: palette, summary: summary)

                comfortBandCard(palette: palette, summary: summary, accent: accent)

                sleepAndBalanceCard(palette: palette, summary: summary)

                patternsCard(palette: palette, summary: summary, accent: accent)
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .contentMargins(.bottom, 32, for: .scrollContent)
        .safeAreaInset(edge: .top, spacing: 0) {
            palette.appBackground
                .opacity(0.94)
                .frame(height: 1)
                .background(palette.appBackground.opacity(0.94).ignoresSafeArea(edges: .top))
        }
        .background(palette.appBackground.ignoresSafeArea())
        .onChange(of: store.selectedRange) { _, _ in
            inspectedPointID = nil
        }
    }

    // MARK: - Header Row

    private func headerRow(palette: SteadyPalette) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("INSIGHTS")
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(palette.textTertiary)
                Text("Trends")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
            }

            Spacer()

            Text(store.selectedRange.headerBadge)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(palette.pillBackground))
        }
        .padding(.bottom, 2)
    }

    // MARK: - 7D / 30D / 90D / All Segmented Selector

    private func rangeSelector(palette: SteadyPalette) -> some View {
        HStack(spacing: 4) {
            ForEach(TrendRange.allCases) { range in
                let isSelected = store.selectedRange == range
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.selectedRange = range
                    }
                } label: {
                    Text(range.rawValue)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.textPrimary : palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? (palette.isDark ? palette.cardElevated : Color.white) : .clear)
                                .shadow(
                                    color: isSelected ? Color.black.opacity(palette.isDark ? 0.25 : 0.08) : .clear,
                                    radius: 4,
                                    x: 0,
                                    y: 2
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(palette.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Weekly / Range Summary Card

    private func summaryCard(palette: SteadyPalette, summary: TrendSummary) -> some View {
        SteadyCard {
            VStack(alignment: .leading, spacing: 10) {
                SteadyCardHeader(
                    title: store.selectedRange.summaryTitle,
                    badge: summary.pillText
                )
                Text(summary.summaryText)
                    .font(.system(size: 14))
                    .lineSpacing(3.5)
                    .foregroundStyle(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Interactive Swift Charts Activity Pace Comfort Band

    private func comfortBandCard(
        palette: SteadyPalette,
        summary: TrendSummary,
        accent: AccentTheme
    ) -> some View {
        let low = store.activityStyle.sweetSpotLow
        let high = store.activityStyle.sweetSpotHigh
        let selectedPoint: TrendChartPoint? = {
            if let id = inspectedPointID,
               let match = summary.points.first(where: { $0.id == id }) {
                return match
            }
            return summary.points.last
        }()

        return SteadyCard {
            VStack(alignment: .leading, spacing: 10) {
                SteadyCardHeader(
                    title: "Activity Pace Comfort Band",
                    badge: selectedPoint?.zone.rawValue ?? "Sweet Spot"
                )

                if summary.points.isEmpty {
                    VStack(spacing: 6) {
                        Text("No pace history yet")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(palette.textSecondary)
                        Text("Connect Apple Health or turn on Sample Mode in Settings to inspect your daily comfort band.")
                            .font(.system(size: 12))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(palette.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                } else {
                    let minX = -0.5
                    let maxX = Double(max(1, summary.points.count - 1)) + 0.5

                    Chart {
                        // Overdoing zone wash
                        RectangleMark(
                            xStart: .value("Start", minX),
                            xEnd: .value("End", maxX),
                            yStart: .value("OverdoingLow", high),
                            yEnd: .value("OverdoingHigh", 100)
                        )
                        .foregroundStyle(SteadyPalette.overdoingCoral.opacity(0.08))

                        // Sweet Spot shaded comfort zone
                        RectangleMark(
                            xStart: .value("Start", minX),
                            xEnd: .value("End", maxX),
                            yStart: .value("SweetLow", low),
                            yEnd: .value("SweetHigh", high)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [accent.primary.opacity(0.18), accent.secondary.opacity(0.26), accent.primary.opacity(0.18)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )

                        // Sweet Spot top & bottom comfort rails
                        RuleMark(y: .value("SweetHigh", high))
                            .foregroundStyle(accent.primary.opacity(0.35))
                            .lineStyle(StrokeStyle(lineWidth: 1))
                        RuleMark(y: .value("SweetLow", low))
                            .foregroundStyle(accent.primary.opacity(0.35))
                            .lineStyle(StrokeStyle(lineWidth: 1))

                        // Resting zone wash
                        RectangleMark(
                            xStart: .value("Start", minX),
                            xEnd: .value("End", maxX),
                            yStart: .value("RestLow", 0),
                            yEnd: .value("RestHigh", low)
                        )
                        .foregroundStyle(SteadyPalette.restingGray.opacity(0.07))

                        // Smooth pace curve
                        ForEach(summary.points) { pt in
                            LineMark(
                                x: .value("Day", Double(pt.index)),
                                y: .value("Pace", pt.paceIndex)
                            )
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [accent.secondary, accent.primary],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        }

                        // Data points with zone-colored rings
                        ForEach(summary.points) { pt in
                            let isActive = selectedPoint?.id == pt.id
                            PointMark(
                                x: .value("Day", Double(pt.index)),
                                y: .value("Pace", pt.paceIndex)
                            )
                            .symbolSize(isActive ? 95 : 58)
                            .foregroundStyle(palette.cardBackground)

                            PointMark(
                                x: .value("Day", Double(pt.index)),
                                y: .value("Pace", pt.paceIndex)
                            )
                            .symbol {
                                Circle()
                                    .fill(palette.cardBackground)
                                    .frame(width: isActive ? 12 : 9, height: isActive ? 12 : 9)
                                    .overlay(
                                        Circle()
                                            .stroke(pt.zone.color(accent: accent), lineWidth: isActive ? 3 : 2.4)
                                    )
                            }
                        }
                    }
                    .chartYScale(domain: 0...100)
                    .chartXScale(domain: minX...maxX)
                    .chartYAxis(.hidden)
                    .chartXAxis {
                        AxisMarks(values: summary.points.map { Double($0.index) }) { value in
                            AxisValueLabel(centered: false, anchor: .top) {
                                if let rawIdx = value.as(Double.self) {
                                    let idx = Int(rawIdx.rounded())
                                    if idx >= 0, idx < summary.points.count {
                                        let pt = summary.points[idx]
                                        let isSelected = selectedPoint?.id == pt.id
                                        Text(pt.label)
                                            .font(.system(size: 10, weight: isSelected ? .bold : .semibold))
                                            .foregroundStyle(isSelected ? palette.textPrimary : palette.textSecondary)
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .chartOverlay { proxy in
                        GeometryReader { geo in
                            ZStack(alignment: .topLeading) {
                                // Zone watermarks matching simulator
                                Text("OVERDOING")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(SteadyPalette.overdoingCoral.opacity(0.8))
                                    .padding(.leading, 8)
                                    .padding(.top, 6)
                                    .allowsHitTesting(false)

                                VStack {
                                    Spacer()
                                    HStack {
                                        Text("RESTING")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundStyle(palette.textTertiary)
                                            .padding(.leading, 8)
                                            .padding(.bottom, 24)
                                        Spacer()
                                    }
                                }
                                .allowsHitTesting(false)

                                // Sweet Spot pill badge
                                if let sweetTopY = proxy.position(forY: high) {
                                    Text("SWEET SPOT")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .tracking(0.4)
                                        .foregroundStyle(accent.primary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(
                                            Capsule()
                                                .fill(palette.cardBackground.opacity(0.92))
                                        )
                                        .overlay(
                                            Capsule()
                                                .stroke(accent.primary.opacity(0.4), lineWidth: 1)
                                        )
                                        .position(x: geo.size.width * 0.78, y: max(18, sweetTopY + 8))
                                        .allowsHitTesting(false)
                                }

                                // Tap / drag inspection layer
                                Rectangle()
                                    .fill(.clear)
                                    .contentShape(Rectangle())
                                    .gesture(
                                        DragGesture(minimumDistance: 0)
                                            .onChanged { value in
                                                let plotFrame = proxy.plotFrame.map { geo[$0] } ?? geo.frame(in: .local)
                                                let xPos = min(max(0, value.location.x - plotFrame.origin.x), plotFrame.width)
                                                if let rawX: Double = proxy.value(atX: xPos) {
                                                    let nearest = summary.points.min {
                                                        abs(Double($0.index) - rawX) < abs(Double($1.index) - rawX)
                                                    }
                                                    if let nearest {
                                                        inspectedPointID = nearest.id
                                                    }
                                                }
                                            }
                                    )
                            }
                        }
                    }
                    .frame(height: 176)

                    // Legend
                    HStack {
                        legendItem(color: SteadyPalette.overdoingCoral.opacity(0.8), label: "Overdoing", palette: palette)
                        Spacer()
                        legendItem(color: accent.primary, label: "Sweet Spot", palette: palette)
                        Spacer()
                        legendItem(color: SteadyPalette.restingGray.opacity(0.75), label: "Resting", palette: palette)
                    }
                    .padding(.top, 2)

                    // Inspection Tooltip Bar
                    if let selectedPoint {
                        HStack {
                            HStack(spacing: 4) {
                                Text("Selected:")
                                    .foregroundStyle(palette.textSecondary)
                                Text(selectedPoint.label)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.textPrimary)
                                Text("· Pace index \(Int(selectedPoint.paceIndex.rounded()))")
                                    .foregroundStyle(palette.textSecondary)
                            }
                            Spacer()
                            Text(selectedPoint.zone.rawValue)
                                .fontWeight(.bold)
                                .foregroundStyle(selectedPoint.zone.color(accent: accent))
                        }
                        .font(.system(size: 11.5))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(palette.cardElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                }
            }
        }
    }

    private func legendItem(color: Color, label: String, palette: SteadyPalette) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(palette.textSecondary)
        }
    }

    // MARK: - Sleep & Balance Consistency Bars

    private func sleepAndBalanceCard(palette: SteadyPalette, summary: TrendSummary) -> some View {
        SteadyCard {
            VStack(alignment: .leading, spacing: 10) {
                SteadyCardHeader(
                    title: "Sleep & Balance Averages",
                    badge: store.selectedRange.avgLabel
                )

                consistencyRow(
                    title: "Sleep Consistency",
                    subtitle: summary.sleepAvgSub,
                    percentage: summary.sleepAvgPct,
                    color: SteadyPalette.sleepPrimary,
                    palette: palette
                )

                Divider()
                    .overlay(palette.borderSubtle)

                consistencyRow(
                    title: "Nervous System Balance",
                    subtitle: summary.balanceAvgSub,
                    percentage: summary.balanceAvgPct,
                    color: SteadyPalette.balancePrimary,
                    palette: palette
                )
            }
        }
    }

    private func consistencyRow(
        title: String,
        subtitle: String,
        percentage: Int,
        color: Color,
        palette: SteadyPalette
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.textSecondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 5) {
                Text(percentage > 0 ? "\(percentage)%" : "--")
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(color)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.ringTrack)
                        Capsule()
                            .fill(color)
                            .frame(width: geo.size.width * CGFloat(max(0, min(100, percentage))) / 100.0)
                            .animation(.easeInOut(duration: 0.35), value: percentage)
                    }
                }
                .frame(width: 92, height: 7)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Simple Patterns Noticed

    private func patternsCard(
        palette: SteadyPalette,
        summary: TrendSummary,
        accent: AccentTheme
    ) -> some View {
        SteadyCard {
            VStack(alignment: .leading, spacing: 10) {
                SteadyCardHeader(
                    title: "Simple Patterns Noticed",
                    badge: "Plain English"
                )

                VStack(spacing: 8) {
                    ForEach(summary.patterns) { pattern in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(pattern.tag.uppercased())
                                .font(.system(size: 10.5, weight: .semibold))
                                .tracking(0.5)
                                .foregroundStyle(accent.primary)
                            Text(pattern.text)
                                .font(.system(size: 13))
                                .lineSpacing(3)
                                .foregroundStyle(palette.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(palette.cardElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    let store = SteadyStore()
    store.useSampleMode = true
    return TrendsView()
        .environmentObject(store)
        .preferredColorScheme(.dark)
}
#endif
