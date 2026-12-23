import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: SteadyStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = SteadyPalette(colorScheme: colorScheme)
        let accent = store.accentTheme

        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 12) {
                headerRow(palette: palette)

                appleHealthCard(palette: palette, accent: accent)

                appearanceCard(palette: palette, accent: accent)

                personalBaselineCard(palette: palette)

                dataExportCard(palette: palette, accent: accent)

                versionFooter(palette: palette)
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 40)
        }
        .contentMargins(.bottom, 32, for: .scrollContent)
        .safeAreaInset(edge: .top, spacing: 0) {
            palette.appBackground
                .opacity(0.94)
                .frame(height: 1)
                .background(palette.appBackground.opacity(0.94).ignoresSafeArea(edges: .top))
        }
        .background(palette.appBackground.ignoresSafeArea())
        .onAppear {
            store.refreshWidgetDiagnostics()
        }
    }

    // MARK: - Header

    private func headerRow(palette: SteadyPalette) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("PREFERENCES")
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(palette.textTertiary)
                Text("Settings")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
            }
            Spacer()
        }
        .padding(.bottom, 2)
    }

    // MARK: - Apple Health Card

    private func appleHealthCard(palette: SteadyPalette, accent: AccentTheme) -> some View {
        SteadyCard {
            VStack(alignment: .leading, spacing: 12) {
                SteadyCardHeader(
                    title: "Apple Health",
                    badge: store.todaySnapshot.healthState.settingsBadge
                )

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Health Data Sync")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.textPrimary)
                        Text(store.formattedLastSync)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textSecondary)
                    }

                    Spacer()

                    Button {
                        Task {
                            await store.refreshHealthData(
                                requestAuthorizationIfNeeded: store.todaySnapshot.healthState == .missing
                            )
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                                .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
                                .animation(
                                    store.isRefreshing ? .linear(duration: 0.7).repeatForever(autoreverses: false) : .default,
                                    value: store.isRefreshing
                                )
                            Text("Refresh")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(palette.textPrimary)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(palette.cardElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(palette.borderStrong, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isRefreshing)
                }

                Divider()
                    .overlay(palette.borderSubtle)

                Toggle(isOn: $store.useSampleMode) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sample Mode")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.textPrimary)
                        Text("Use sample data when HealthKit isn’t available")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textSecondary)
                    }
                }
                .tint(accent.primary)

                if let note = store.healthStatusNote, !store.useSampleMode {
                    Text(note)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider()
                    .overlay(palette.borderSubtle)

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Widget Snapshot")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(palette.textPrimary)
                        Text("Source: \(store.lastWidgetSource.displayLabel) · Fetched: \(store.formattedWidgetFetchedAt)")
                            .font(.system(size: 11.5))
                            .monospacedDigit()
                            .foregroundStyle(palette.textSecondary)
                    }

                    Spacer()

                    Text(store.lastWidgetIsStale ? "Stale" : "Fresh")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(store.lastWidgetIsStale ? SteadyPalette.partialAmber : accent.primary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(store.lastWidgetIsStale ? SteadyPalette.partialAmber.opacity(0.16) : accent.softFill)
                        )
                }
            }
        }
    }

    // MARK: - Appearance & 6 Accent Swatches Card

    private func appearanceCard(palette: SteadyPalette, accent: AccentTheme) -> some View {
        SteadyCard {
            VStack(alignment: .leading, spacing: 14) {
                SteadyCardHeader(
                    title: "Appearance",
                    badge: store.appearanceMode.badgeText
                )

                // Day / Night / System Segmented Control
                HStack(spacing: 4) {
                    ForEach(AppearanceMode.allCases) { mode in
                        let isSelected = store.appearanceMode == mode
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.appearanceMode = mode
                            }
                        } label: {
                            Text(mode.title)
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
                        .fill(palette.isDark ? palette.appBackground.opacity(0.6) : palette.cardElevated)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(palette.borderSubtle, lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: 10) {
                    Text("Accent Theme")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.textSecondary)

                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6),
                        spacing: 8
                    ) {
                        ForEach(AccentTheme.allCases) { theme in
                            let isSelected = store.accentTheme == theme
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    store.accentTheme = theme
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    Circle()
                                        .fill(theme.gradient)
                                        .frame(width: 24, height: 24)
                                        .shadow(color: theme.glow, radius: 6)

                                    Text(theme.displayName)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(isSelected ? palette.textPrimary : palette.textSecondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                                .padding(.vertical, 8)
                                .padding(.horizontal, 2)
                                .frame(maxWidth: .infinity)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(isSelected ? theme.softFill : palette.cardElevated)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(isSelected ? theme.primary : .clear, lineWidth: 1.8)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Personal Baseline Card

    private func personalBaselineCard(palette: SteadyPalette) -> some View {
        SteadyCard {
            VStack(alignment: .leading, spacing: 12) {
                SteadyCardHeader(title: "Personal Baseline")

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sleep Target")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.textPrimary)
                        Text("Adjusts your daily Sleep ring")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textSecondary)
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        Button {
                            store.adjustSleepTarget(by: -15)
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(palette.textPrimary)
                                .frame(width: 26, height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(palette.pillBackground)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Decrease sleep target")

                        Text(SteadyEngine.formatDuration(minutes: Double(store.sleepTargetMinutes)))
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(palette.textPrimary)
                            .frame(minWidth: 52)

                        Button {
                            store.adjustSleepTarget(by: 15)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(palette.textPrimary)
                                .frame(width: 26, height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(palette.pillBackground)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Increase sleep target")
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.cardElevated)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(palette.borderSubtle, lineWidth: 1)
                    )
                }

                Divider()
                    .overlay(palette.borderSubtle)

                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Activity Style")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.textPrimary)
                        Text("Sets your comfort band sensitivity")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textSecondary)
                    }

                    HStack(spacing: 4) {
                        ForEach(ActivityStyle.allCases) { style in
                            let isSelected = store.activityStyle == style
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    store.activityStyle = style
                                }
                            } label: {
                                Text(style.title)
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
                            .fill(palette.isDark ? palette.appBackground.opacity(0.6) : palette.cardElevated)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(palette.borderSubtle, lineWidth: 1)
                    )
                }
            }
        }
    }

    // MARK: - Data & CSV Export Card

    private func dataExportCard(palette: SteadyPalette, accent: AccentTheme) -> some View {
        SteadyCard {
            VStack(alignment: .leading, spacing: 12) {
                SteadyCardHeader(title: "Data & Export")

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Export Wellness Data")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.textPrimary)
                        Text("Share daily scores, metrics & check-ins as CSV")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textSecondary)
                    }

                    Spacer()

                    ShareLink(
                        item: store.makeCSVExportURL(),
                        subject: Text("Steady Wellness Export"),
                        message: Text("Daily Body Battery, Sleep, Balance, Activity, and check-ins from Steady.")
                    ) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 12, weight: .semibold))
                            Text("CSV")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(accent.primary)
                        .padding(.horizontal, 13)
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
                }
            }
        }
    }

    // MARK: - Dynamic Version Footer

    private func versionFooter(palette: SteadyPalette) -> some View {
        VStack(spacing: 4) {
            Text("Steady · Private on-device wellness")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.textTertiary)
            Text(store.appVersionFooter)
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(palette.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }
}

#if DEBUG
#Preview {
    SettingsView()
        .environmentObject(SteadyStore())
        .preferredColorScheme(.dark)
}
#endif
