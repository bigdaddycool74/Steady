import SwiftUI
import WidgetKit

// MARK: - Timeline Entry & Provider

struct SteadyWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct SteadyWidgetProvider: TimelineProvider {
    private static let normalRefreshMinutes = 30
    private static let staleRetryMinutes = 15

    func placeholder(in context: Context) -> SteadyWidgetEntry {
        SteadyWidgetEntry(date: Date(), snapshot: .previewPlaceholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (SteadyWidgetEntry) -> Void) {
        let now = Date()
        let snapshot: WidgetSnapshot
        if context.isPreview {
            snapshot = .previewPlaceholder
        } else {
            snapshot = SharedSnapshotStore.load(referenceDate: now)
        }
        completion(SteadyWidgetEntry(date: now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SteadyWidgetEntry>) -> Void) {
        let now = Date()
        let snapshot = SharedSnapshotStore.load(referenceDate: now)
        let entry = SteadyWidgetEntry(date: now, snapshot: snapshot)

        // Adaptive retry cadence: 15 min on stale/missing/fallback entries vs 30 min on clean fresh reads
        let refreshMinutes = (snapshot.isStale || snapshot.battery == nil || snapshot.source == .localCacheStale)
            ? Self.staleRetryMinutes
            : Self.normalRefreshMinutes
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: refreshMinutes, to: now)
            ?? now.addingTimeInterval(TimeInterval(refreshMinutes * 60))
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }
}

// MARK: - Widget Entry View

struct SteadyWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemColorScheme
    let entry: SteadyWidgetEntry

    private var effectiveColorScheme: ColorScheme {
        switch entry.snapshot.appearanceMode {
        case .day: return .light
        case .night: return .dark
        case .system: return systemColorScheme
        }
    }

    private var palette: SteadyPalette {
        SteadyPalette(colorScheme: effectiveColorScheme)
    }

    var body: some View {
        Group {
            switch family {
            case .systemMedium:
                mediumWidgetView
            default:
                smallWidgetView
            }
        }
        .containerBackground(for: .widget) {
            palette.isDark ? Color(hex: 0x0A0B0E) : Color(hex: 0xF7F8FA)
        }
    }

    // MARK: - Small Widget (.systemSmall)
    // Single hero Body Battery segmented ring only, with date and status ("Charging · Good baseline")

    private var smallWidgetView: some View {
        let snap = entry.snapshot
        let accent = snap.accentTheme

        return VStack(spacing: 6) {
            HStack {
                Text("Steady")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                Text(snap.shortDateLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
            }

            ZStack {
                SegmentedRingView(
                    percentage: snap.battery,
                    segments: 4,
                    lineWidth: 8,
                    primaryColor: accent.primary,
                    secondaryColor: accent.secondary,
                    trackColor: palette.ringTrack,
                    glowRadius: 4
                )
                .frame(width: 88, height: 88)

                VStack(spacing: 1) {
                    SteadyBoltIcon(
                        primaryColor: accent.primary,
                        secondaryColor: accent.secondary,
                        size: 13,
                        glowRadius: 3
                    )

                    Text(snap.battery.map { "\($0)%" } ?? "--")
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(palette.textPrimary)
                }
            }

            HStack(spacing: 4) {
                if snap.healthState == .partial || snap.healthState == .missing || snap.isStale {
                    Circle()
                        .fill(snap.isStale ? SteadyPalette.partialAmber : snap.healthState.dotColor)
                        .frame(width: 6, height: 6)
                }
                Text(snap.statusText)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(statusColor(for: snap, accent: accent))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .padding(.vertical, 2)
    }

    private func statusColor(for snap: WidgetSnapshot, accent: AccentTheme) -> Color {
        switch snap.healthState {
        case .connected, .sample:
            return accent.primary
        case .partial:
            return SteadyPalette.partialAmber
        case .missing:
            return palette.textSecondary
        }
    }

    // MARK: - Medium Widget (.systemMedium)
    // Hero Body Battery ring + 3 miniature rings (Sleep, Balance, Activity) on the left,
    // paired with plain-English daily takeaway on the right.

    private var mediumWidgetView: some View {
        let snap = entry.snapshot
        let accent = snap.accentTheme

        return HStack(spacing: 14) {
            // Left column: Hero Body Battery ring + 3 miniature rings
            VStack(spacing: 8) {
                ZStack {
                    SegmentedRingView(
                        percentage: snap.battery,
                        segments: 4,
                        lineWidth: 7.5,
                        primaryColor: accent.primary,
                        secondaryColor: accent.secondary,
                        trackColor: palette.ringTrack,
                        glowRadius: 4
                    )
                    .frame(width: 78, height: 78)

                    VStack(spacing: 0) {
                        SteadyBoltIcon(
                            primaryColor: accent.primary,
                            secondaryColor: accent.secondary,
                            size: 11,
                            glowRadius: 2
                        )
                        Text(snap.battery.map { "\($0)%" } ?? "--")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(palette.textPrimary)
                        Text("BATTERY")
                            .font(.system(size: 7.5, weight: .semibold))
                            .foregroundStyle(palette.textTertiary)
                    }
                }

                HStack(spacing: 8) {
                    widgetMiniRing(
                        value: snap.sleepPct,
                        label: "Sleep",
                        primary: SteadyPalette.sleepPrimary,
                        secondary: SteadyPalette.sleepSecondary
                    )
                    widgetMiniRing(
                        value: snap.balancePct,
                        label: "Balance",
                        primary: SteadyPalette.balancePrimary,
                        secondary: SteadyPalette.balanceSecondary
                    )
                    widgetMiniRing(
                        value: snap.activityPct,
                        label: "Activity",
                        primary: SteadyPalette.activityPrimary,
                        secondary: SteadyPalette.activitySecondary
                    )
                }
            }
            .frame(width: 146)

            // Right column: Header + status + plain-English daily takeaway
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Steady")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                    Spacer()
                    Text(snap.shortDateLabel)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                }

                HStack(spacing: 5) {
                    if snap.healthState == .partial || snap.healthState == .missing || snap.isStale {
                        Circle()
                            .fill(snap.isStale ? SteadyPalette.partialAmber : snap.healthState.dotColor)
                            .frame(width: 6, height: 6)
                    }
                    Text(snap.statusText)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(statusColor(for: snap, accent: accent))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Text(snap.widgetTakeaway)
                    .font(.system(size: 11.5, weight: .regular))
                    .lineSpacing(2)
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.pillBackground)
                    )
            }
        }
    }

    private func widgetMiniRing(
        value: Int?,
        label: String,
        primary: Color,
        secondary: Color
    ) -> some View {
        VStack(spacing: 2) {
            ZStack {
                SegmentedRingView(
                    percentage: value,
                    segments: 3,
                    lineWidth: 3.5,
                    primaryColor: primary,
                    secondaryColor: secondary,
                    trackColor: palette.ringTrack,
                    glowRadius: 2
                )
                .frame(width: 34, height: 34)

                Text(value.map(String.init) ?? "--")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.textPrimary)
            }

            Text(label)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(palette.textSecondary)
                .lineLimit(1)
        }
    }
}

// MARK: - Widget Definition & Bundle

struct SteadyBatteryWidget: Widget {
    let kind: String = "SteadyBatteryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SteadyWidgetProvider()) { entry in
            SteadyWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Steady Body Battery")
        .description("Glance at your daily Body Battery, Sleep, Balance, Activity, and plain-English takeaway.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct SteadyWidgetsBundle: WidgetBundle {
    var body: some Widget {
        SteadyBatteryWidget()
    }
}

#if DEBUG
#Preview("Small", as: .systemSmall) {
    SteadyBatteryWidget()
} timeline: {
    SteadyWidgetEntry(date: .now, snapshot: .placeholder)
}

#Preview("Medium", as: .systemMedium) {
    SteadyBatteryWidget()
} timeline: {
    SteadyWidgetEntry(date: .now, snapshot: .placeholder)
}
#endif
