import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var store: SteadyStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = SteadyPalette(colorScheme: colorScheme)
        let snapshot = store.todaySnapshot
        let accent = store.accentTheme

        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 12) {
                headerRow(palette: palette, snapshot: snapshot)

                heroBatteryCard(palette: palette, snapshot: snapshot, accent: accent)

                supportingRingsRow(palette: palette, snapshot: snapshot)

                if let selectedRing = store.selectedRing {
                    ringBreakdownCard(
                        breakdown: store.breakdown(for: selectedRing),
                        palette: palette
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                dailySummaryBanner(palette: palette, snapshot: snapshot, accent: accent)

                takeawayCard(palette: palette, snapshot: snapshot)

                highlightsCard(palette: palette, snapshot: snapshot)

                feelingCheckinCard(palette: palette, accent: accent)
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
        .refreshable {
            await store.refreshHealthData(requestAuthorizationIfNeeded: false)
        }
    }

    // MARK: - Header Row

    private func headerRow(palette: SteadyPalette, snapshot: DailyScoreSnapshot) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("STEADY")
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(palette.textTertiary)
                Text(WidgetSnapshot.formatShortDate(snapshot.date))
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
            }

            Spacer()

            Button {
                Task {
                    await store.refreshHealthData(
                        requestAuthorizationIfNeeded: snapshot.healthState == .missing
                    )
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(snapshot.healthState.dotColor)
                        .frame(width: 7, height: 7)
                        .shadow(color: snapshot.healthState.dotColor.opacity(0.75), radius: 4)

                    Text(snapshot.healthState.pillTitle)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(palette.cardBackground)
                )
                .overlay(
                    Capsule()
                        .stroke(palette.borderSubtle, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Apple Health status: \(snapshot.healthState.pillTitle)")
        }
        .padding(.bottom, 4)
    }

    // MARK: - Hero Body Battery Card

    private func heroBatteryCard(
        palette: SteadyPalette,
        snapshot: DailyScoreSnapshot,
        accent: AccentTheme
    ) -> some View {
        let isSelected = store.selectedRing == .battery

        return Button {
            store.toggleRingDetail(.battery)
        } label: {
            ZStack(alignment: .top) {
                // Subtle top radial glow
                RadialGradient(
                    colors: [accent.softFill, .clear],
                    center: .top,
                    startRadius: 10,
                    endRadius: 150
                )
                .frame(height: 140)
                .allowsHitTesting(false)

                VStack(spacing: 8) {
                    ZStack {
                        SegmentedRingView(
                            percentage: snapshot.battery,
                            segments: 4,
                            lineWidth: 14,
                            primaryColor: accent.primary,
                            secondaryColor: accent.secondary,
                            trackColor: palette.ringTrack,
                            glowRadius: 7
                        )
                        .frame(width: 196, height: 196)

                        VStack(spacing: 2) {
                            SteadyBoltIcon(
                                primaryColor: accent.primary,
                                secondaryColor: accent.secondary,
                                size: 22,
                                glowRadius: 6
                            )
                            .padding(.bottom, 2)

                            if let battery = snapshot.battery {
                                HStack(alignment: .firstTextBaseline, spacing: 1) {
                                    Text("\(battery)")
                                        .font(.system(size: 46, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(palette.textPrimary)
                                    Text("%")
                                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                                        .foregroundStyle(palette.textSecondary)
                                }
                            } else {
                                Text("--")
                                    .font(.system(size: 46, weight: .bold, design: .rounded))
                                    .foregroundStyle(palette.textPrimary)
                            }

                            Text("BODY BATTERY")
                                .font(.system(size: 11.5, weight: .semibold))
                                .tracking(1.0)
                                .foregroundStyle(palette.textTertiary)
                                .padding(.top, 2)
                        }
                    }

                    Text(snapshot.statusText)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(accent.primary)

                    if snapshot.healthState == .missing {
                        HStack(spacing: 10) {
                            Button {
                                Task { await store.connectAppleHealth() }
                            } label: {
                                Text("Connect Apple Health")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(accent.primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(accent.softFill)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(accent.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)

                            Button {
                                store.useSampleMode = true
                            } label: {
                                Text("Sample Mode")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(palette.textSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(palette.cardElevated)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(palette.borderSubtle, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(.vertical, 18)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
            }
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(palette.cardBackground)
            )
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(isSelected ? accent.border : palette.borderSubtle, lineWidth: isSelected ? 1.5 : 1)
            )
            .shadow(
                color: isSelected ? accent.softFill : palette.cardShadow,
                radius: isSelected ? 14 : (palette.isDark ? 12 : 8),
                x: 0,
                y: 4
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Body Battery details")
    }

    // MARK: - 3 Supporting Rings Row

    private func supportingRingsRow(palette: SteadyPalette, snapshot: DailyScoreSnapshot) -> some View {
        HStack(spacing: 10) {
            miniRingCard(
                ringType: .sleep,
                title: "Sleep",
                percentage: snapshot.sleepPct,
                subtitle: snapshot.sleepSub,
                primaryColor: SteadyPalette.sleepPrimary,
                secondaryColor: SteadyPalette.sleepSecondary,
                palette: palette
            )

            miniRingCard(
                ringType: .balance,
                title: "Balance",
                percentage: snapshot.balancePct,
                subtitle: snapshot.balanceSub,
                primaryColor: SteadyPalette.balancePrimary,
                secondaryColor: SteadyPalette.balanceSecondary,
                palette: palette
            )

            miniRingCard(
                ringType: .activity,
                title: "Activity",
                percentage: snapshot.activityPct,
                subtitle: snapshot.activitySub,
                primaryColor: SteadyPalette.activityPrimary,
                secondaryColor: SteadyPalette.activitySecondary,
                palette: palette
            )
        }
    }

    private func miniRingCard(
        ringType: RingType,
        title: String,
        percentage: Int?,
        subtitle: String,
        primaryColor: Color,
        secondaryColor: Color,
        palette: SteadyPalette
    ) -> some View {
        let isSelected = store.selectedRing == ringType

        return Button {
            store.toggleRingDetail(ringType)
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    SegmentedRingView(
                        percentage: percentage,
                        segments: 3,
                        lineWidth: 6.5,
                        primaryColor: primaryColor,
                        secondaryColor: secondaryColor,
                        trackColor: palette.ringTrack,
                        glowRadius: 4
                    )
                    .frame(width: 68, height: 68)

                    Text(percentage.map { "\($0)%" } ?? "--")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(palette.textPrimary)
                }

                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .padding(.vertical, 13)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(palette.cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(isSelected ? primaryColor.opacity(0.55) : palette.borderSubtle, lineWidth: isSelected ? 1.5 : 1)
            )
            .shadow(
                color: isSelected ? primaryColor.opacity(0.22) : palette.cardShadow,
                radius: isSelected ? 12 : 6,
                x: 0,
                y: 3
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) details")
    }

    // MARK: - Inline Ring Breakdown Card

    private func ringBreakdownCard(breakdown: RingBreakdown, palette: SteadyPalette) -> some View {
        SteadyCard(borderColor: breakdown.accentColor.opacity(0.42), padding: 15) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(breakdown.accentColor)
                            .frame(width: 8, height: 8)
                            .shadow(color: breakdown.accentColor.opacity(0.6), radius: 4)
                        Text("\(breakdown.title) Breakdown")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(palette.textPrimary)
                    }

                    Spacer()

                    Button {
                        store.toggleRingDetail(breakdown.type)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(palette.pillBackground))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close breakdown")
                }

                HStack(spacing: 8) {
                    ForEach(breakdown.metrics) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.label.uppercased())
                                .font(.system(size: 9.5, weight: .semibold))
                                .tracking(0.4)
                                .foregroundStyle(palette.textTertiary)
                                .lineLimit(1)
                            Text(item.value)
                                .font(.system(size: 13, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(palette.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(palette.cardElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                }

                Text(breakdown.description)
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Plain-English Daily Summary Banner

    private func dailySummaryBanner(
        palette: SteadyPalette,
        snapshot: DailyScoreSnapshot,
        accent: AccentTheme
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(accent.primary)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(accent.softFill)
                )

            Text(snapshot.summaryText)
                .font(.system(size: 13.5))
                .lineSpacing(3)
                .foregroundStyle(palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accent.softFill, palette.cardBackground.opacity(0.6)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(accent.border, lineWidth: 1)
        )
    }

    // MARK: - Today's Takeaway Card

    private func takeawayCard(palette: SteadyPalette, snapshot: DailyScoreSnapshot) -> some View {
        SteadyCard {
            VStack(alignment: .leading, spacing: 10) {
                SteadyCardHeader(title: "Today's Takeaway", badge: snapshot.takeawayBadge)
                Text(snapshot.takeawayText)
                    .font(.system(size: 14))
                    .lineSpacing(3.5)
                    .foregroundStyle(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Highlights Card

    private func highlightsCard(palette: SteadyPalette, snapshot: DailyScoreSnapshot) -> some View {
        SteadyCard {
            VStack(alignment: .leading, spacing: 10) {
                SteadyCardHeader(
                    title: "Highlights",
                    badge: snapshot.highlights.count == 1 ? "1 signal" : "\(snapshot.highlights.count) signals"
                )

                VStack(spacing: 9) {
                    ForEach(snapshot.highlights) { item in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(item.color)
                                .frame(width: 8, height: 8)
                                .shadow(color: item.color.opacity(0.5), radius: 4)

                            VStack(alignment: .leading, spacing: 1.5) {
                                Text(item.label)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(palette.textPrimary)
                                Text(item.subtitle)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(palette.textSecondary)
                            }

                            Spacer(minLength: 8)

                            Text(item.value)
                                .font(.system(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(palette.textPrimary)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(palette.cardElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                }
            }
        }
    }

    // MARK: - Inline 1-Tap Feeling Check-in (No Floating Top Toasts)

    private func feelingCheckinCard(palette: SteadyPalette, accent: AccentTheme) -> some View {
        let current = store.todayCheckin

        return SteadyCard {
            VStack(alignment: .leading, spacing: 10) {
                SteadyCardHeader(
                    title: "How do you feel right now?",
                    badge: current != nil ? "Saved" : "Optional"
                )

                HStack(spacing: 8) {
                    ForEach(FeelingCheckin.allCases) { feeling in
                        let isSelected = current == feeling
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.toggleCheckin(feeling)
                            }
                        } label: {
                            VStack(spacing: 4) {
                                Text(feeling.title)
                                    .font(.system(size: 12.5, weight: .semibold))
                                Text(feeling.nudgeLabel)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .opacity(0.8)
                            }
                            .foregroundStyle(isSelected ? accent.primary : palette.textSecondary)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 6)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(isSelected ? accent.softFill : palette.cardElevated)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(isSelected ? accent.border : palette.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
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
    return TodayView()
        .environmentObject(store)
        .preferredColorScheme(.dark)
}
#endif
