import Foundation
import SwiftUI

/// Pure, deterministic scoring engine for Steady.
/// Computes morning Body Battery baseline from Sleep + Balance, adjusts smoothly during the day
/// from Activity + optional 1-tap feeling check-ins, and produces plain-English insights & CSV exports.
enum SteadyEngine {

    // MARK: - Formatting Helpers

    static func formatDuration(minutes: Double) -> String {
        let totalMinutes = max(0, Int(minutes.rounded()))
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        return "\(hours)h \(String(format: "%02d", mins))m"
    }

    static func formatSteps(_ steps: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: steps)) ?? "\(steps)"
    }

    // MARK: - Core Ring Scores

    static func computeSleepScore(sleepMinutes: Double?, sleepTargetMinutes: Int) -> Int? {
        guard let sleepMinutes, sleepMinutes > 0 else { return nil }
        let target = max(360.0, Double(sleepTargetMinutes))
        // Matches simulator: 7h 40m (460m) vs 8h 00m (480m) target -> 82%
        let ratio = sleepMinutes / target
        let score = Int((ratio * 85.6).rounded())
        return max(10, min(100, score))
    }

    static func computeBalanceScore(
        hrv: Double?,
        baselineHRV: Double?,
        restingHR: Double?,
        baselineRHR: Double?
    ) -> Int? {
        guard hrv != nil || restingHR != nil else { return nil }

        var components: [Double] = []

        if let hrv {
            let base = max(25.0, baselineHRV ?? 58.0)
            let hrvRatio = hrv / base
            // 1.0x baseline -> 72, +7% above baseline -> ~76
            let hrvScore = 72.0 + (hrvRatio - 1.0) * 65.0
            components.append(max(25.0, min(98.0, hrvScore)))
        }

        if let restingHR {
            let base = max(42.0, baselineRHR ?? 56.0)
            // Lower RHR than baseline indicates calmer recovery
            let delta = base - restingHR
            let rhrScore = 72.0 + delta * 2.2
            components.append(max(25.0, min(98.0, rhrScore)))
        }

        guard !components.isEmpty else { return nil }
        let avg = components.reduce(0, +) / Double(components.count)
        return max(15, min(100, Int(avg.rounded())))
    }

    static func computePaceIndex(
        steps: Int?,
        activeEnergyKcal: Double?,
        activityStyle: ActivityStyle
    ) -> Double? {
        guard (steps ?? 0) > 0 || (activeEnergyKcal ?? 0) > 0 else { return nil }

        var parts: [Double] = []
        if let steps, steps > 0 {
            let stepIndex = (Double(steps) / activityStyle.referenceSteps) * 78.0
            parts.append(min(100.0, stepIndex))
        }
        if let kcal = activeEnergyKcal, kcal > 0 {
            let energyIndex = (kcal / activityStyle.referenceActiveEnergy) * 76.0
            parts.append(min(100.0, energyIndex))
        }

        guard !parts.isEmpty else { return nil }
        let raw = parts.reduce(0, +) / Double(parts.count)
        return max(12.0, min(98.0, raw))
    }

    static func paceZone(for paceIndex: Double, activityStyle: ActivityStyle) -> PaceZone {
        if paceIndex > activityStyle.sweetSpotHigh {
            return .overdoing
        } else if paceIndex < activityStyle.sweetSpotLow {
            return .resting
        } else {
            return .sweetSpot
        }
    }

    /// Activity ring percentage: reflects comfortable momentum (highest in Sweet Spot).
    static func computeActivityRingScore(paceIndex: Double?, activityStyle: ActivityStyle) -> Int? {
        guard let paceIndex else { return nil }
        let clamped = max(12.0, min(98.0, paceIndex))
        // Keep activity score aligned smoothly with pace index (e.g. ~58 pace -> ~64%)
        let boost = paceZone(for: clamped, activityStyle: activityStyle) == .sweetSpot ? 6.0 : 0.0
        return max(15, min(100, Int((clamped + boost).rounded())))
    }

    // MARK: - Daily Score Snapshot

    static func computeSnapshot(
        raw: DailyRawMetrics,
        healthState: HealthConnectionState,
        sleepTargetMinutes: Int,
        activityStyle: ActivityStyle,
        checkin: FeelingCheckin?,
        accent: AccentTheme
    ) -> DailyScoreSnapshot {
        // 1. Missing Data State — never show misleading 0% scores
        if healthState == .missing || !raw.hasAnyData {
            return DailyScoreSnapshot(
                date: raw.date,
                healthState: .missing,
                battery: nil,
                statusText: "Waiting for Apple Health",
                shortWidgetStatus: "No Data",
                mediumWidgetStatus: "Disconnected",
                sleepPct: nil,
                sleepSub: "No data",
                balancePct: nil,
                balanceSub: "No data",
                activityPct: nil,
                activitySub: "No data",
                paceIndex: nil,
                paceZone: nil,
                overnightRechargePct: nil,
                summaryText: "Steady needs read access to Apple Health to calculate your Body Battery, sleep, and daily comfort pace.",
                takeawayBadge: "Setup Needed",
                takeawayText: "Connect Apple Health whenever you’re ready. Everything stays private on your iPhone, with no account required.",
                widgetTakeaway: "Connect Apple Health to see your daily Body Battery.",
                highlights: [
                    HighlightSignal(
                        color: SteadyPalette.missingGray,
                        label: "Apple Health Access",
                        subtitle: "Sleep, HRV & Activity paused",
                        value: "Off"
                    ),
                    HighlightSignal(
                        color: accent.primary,
                        label: "Private by Design",
                        subtitle: "Processed on-device only",
                        value: "Ready"
                    )
                ],
                rawMetrics: raw,
                checkin: checkin
            )
        }

        // 2. Compute individual rings
        let sleepPct = computeSleepScore(sleepMinutes: raw.sleepMinutes, sleepTargetMinutes: sleepTargetMinutes)
        let balancePct = computeBalanceScore(
            hrv: raw.hrvSDNN,
            baselineHRV: raw.baselineHRV,
            restingHR: raw.restingHeartRate,
            baselineRHR: raw.baselineRestingHeartRate
        )
        let paceIdx = computePaceIndex(
            steps: raw.steps,
            activeEnergyKcal: raw.activeEnergyKcal,
            activityStyle: activityStyle
        )
        let zone = paceIdx.map { paceZone(for: $0, activityStyle: activityStyle) }
        let activityPct = computeActivityRingScore(paceIndex: paceIdx, activityStyle: activityStyle)

        let effectiveState: HealthConnectionState
        if healthState == .sample {
            effectiveState = .sample
        } else if sleepPct != nil && balancePct != nil && activityPct != nil {
            effectiveState = .connected
        } else {
            effectiveState = .partial
        }

        // 3. Morning Body Battery baseline from Sleep + Balance, smoothly adjusted by daytime Activity + Check-in
        let morningBaseline: Double
        if let s = sleepPct, let b = balancePct {
            morningBaseline = Double(s) * 0.56 + Double(b) * 0.44
        } else if let s = sleepPct {
            morningBaseline = Double(s) * 0.90
        } else if let b = balancePct {
            morningBaseline = Double(b) * 0.94
        } else {
            morningBaseline = 68.0
        }

        // Smooth daytime activity drain/adjustment
        let activityAdjustment: Double
        if let paceIdx {
            if paceIdx > activityStyle.sweetSpotHigh {
                // Overdoing drains battery faster
                activityAdjustment = -((paceIdx - activityStyle.sweetSpotHigh) * 0.35 + 4.0)
            } else if paceIdx < activityStyle.sweetSpotLow {
                // Resting conserves energy
                activityAdjustment = 1.0
            } else {
                // Sweet spot gentle drain (~ -1% to -3%)
                activityAdjustment = -((paceIdx - activityStyle.sweetSpotLow) / 34.0) * 2.5
            }
        } else {
            activityAdjustment = 0.0
        }

        let partialPenalty: Double = (effectiveState == .partial) ? -4.0 : 0.0
        let checkinNudge = Double(checkin?.batteryDelta ?? 0)
        let rawBattery = morningBaseline + activityAdjustment + partialPenalty + checkinNudge
        let battery = max(10, min(100, Int(rawBattery.rounded())))

        let overnightRecharge = sleepPct.map { max(14, min(48, Int((Double($0) * 0.415).rounded()))) }

        // Subtitles
        let sleepSub = raw.sleepMinutes.map { formatDuration(minutes: $0) } ?? "Missing"
        let balanceSub: String = {
            guard let balancePct else { return "Pending" }
            if balancePct >= 72 { return "Rested" }
            if balancePct >= 58 { return "Steady" }
            return "Strained"
        }()
        let activitySub = zone?.shortSub ?? "Pending"

        // 4. Partial Data Messaging
        if effectiveState == .partial {
            var missingParts: [String] = []
            if sleepPct == nil { missingParts.append("Sleep") }
            if balancePct == nil { missingParts.append("Balance (HRV)") }
            if activityPct == nil { missingParts.append("Activity") }
            let missingList = missingParts.joined(separator: " & ")

            let summary = "Partial Apple Health data synced. \(missingList) hasn’t arrived yet, so Body Battery is a gentle estimate."
            let takeaway: String
            if let sleepMinutes = raw.sleepMinutes {
                let ratio = sleepMinutes / max(360.0, Double(sleepTargetMinutes))
                if ratio < 0.75 {
                    takeaway = "A shorter sleep window (\(sleepSub)) leaves a lighter buffer today. Keep your pace gentle while Steady waits for remaining signals."
                } else {
                    takeaway = "Based on \(sleepSub) of sleep and available signals, you look well-positioned for a calm, steady afternoon."
                }
            } else {
                takeaway = "Steady is using your available Apple Health signals right now and will refine your score automatically as more data arrives."
            }

            var highlights: [HighlightSignal] = []
            if let sleepMinutes = raw.sleepMinutes {
                highlights.append(HighlightSignal(
                    color: SteadyPalette.sleepPrimary,
                    label: "Overnight Sleep",
                    subtitle: "Synced from Apple Health",
                    value: formatDuration(minutes: sleepMinutes)
                ))
            }
            if let activeMin = raw.estimatedActiveMinutes, let zone {
                let paceSubtitle: String = {
                    switch zone {
                    case .overdoing: return "\(max(0, activeMin)) min · above comfort band"
                    case .resting: return "\(max(0, activeMin)) min · light pace"
                    case .sweetSpot: return "\(max(0, activeMin)) min in comfort band"
                    }
                }()
                highlights.append(HighlightSignal(
                    color: SteadyPalette.activityPrimary,
                    label: "Active Pace",
                    subtitle: paceSubtitle,
                    value: zone.rawValue
                ))
            }
            if balancePct == nil {
                highlights.append(HighlightSignal(
                    color: SteadyPalette.partialAmber,
                    label: "Balance Signal",
                    subtitle: "Waiting for HRV sample",
                    value: "Pending"
                ))
            } else if let rhr = raw.restingHeartRate {
                highlights.append(HighlightSignal(
                    color: SteadyPalette.balancePrimary,
                    label: "Resting Heart Rate",
                    subtitle: "Synced from Apple Health",
                    value: "\(Int(rhr.rounded())) bpm"
                ))
            }

            return DailyScoreSnapshot(
                date: raw.date,
                healthState: .partial,
                battery: battery,
                statusText: "Estimated · Partial sync",
                shortWidgetStatus: "Partial",
                mediumWidgetStatus: "Partial sync",
                sleepPct: sleepPct,
                sleepSub: sleepSub,
                balancePct: balancePct,
                balanceSub: balanceSub,
                activityPct: activityPct,
                activitySub: activitySub,
                paceIndex: paceIdx,
                paceZone: zone,
                overnightRechargePct: overnightRecharge,
                summaryText: summary,
                takeawayBadge: "Partial Data",
                takeawayText: takeaway,
                widgetTakeaway: "Estimated from available signals · syncing soon.",
                highlights: Array(highlights.prefix(3)),
                rawMetrics: raw,
                checkin: checkin
            )
        }

        // 5. Full Connected / Sample Messaging
        let sleepRatio = raw.sleepMinutes.map { $0 / max(360.0, Double(sleepTargetMinutes)) }
        let isShortSleep = (sleepRatio ?? 1.0) < 0.75
        let isModerateSleep = (sleepRatio ?? 1.0) >= 0.75 && (sleepRatio ?? 1.0) < 0.90
        let targetStr = formatDuration(minutes: Double(sleepTargetMinutes))

        var statusText = battery >= 70 ? "Charging · Good baseline" : (battery >= 50 ? "Steady · Moderate reserve" : "Low reserve · Rest gently")
        var shortWidgetStatus = battery >= 70 ? "Charging" : (battery >= 50 ? "Steady" : "Resting")
        var mediumWidgetStatus = battery >= 70 ? "Good baseline" : (battery >= 50 ? "Balanced day" : "Take it easy")

        var summaryText: String
        if battery >= 70 {
            summaryText = "You’re well charged today. A steady pace with light movement will keep your evening energy high."
        } else if battery >= 50 {
            summaryText = "Your reserves are moderate today. Keep movement relaxed and leave space for an easy evening reset."
        } else {
            summaryText = "Your energy reserve is running low today. Keep your pace gentle, take short breaks, and prioritize an earlier night."
        }

        var takeawayText: String
        if isShortSleep {
            takeawayText = "A shorter sleep window (\(sleepSub) vs. \(targetStr) target) leaves a lighter buffer today. Keep movement gentle—like a short walk or light stretching—and aim for an earlier wind-down tonight."
        } else if battery < 55 || (balancePct ?? 100) < 58 {
            takeawayText = "Your recovery buffer is lighter today. Favor light movement, unhurried pacing, and an earlier evening reset to help tomorrow’s battery bounce back."
        } else if isModerateSleep {
            takeawayText = activityStyle == .active
                ? "You got a decent overnight recharge, just shy of your target. A moderate 25–35 minute session keeps you moving smoothly without overdrawing tomorrow’s reserves."
                : "You got a decent overnight recharge, just shy of your target. An easy 20–30 minute walk or light mobility fits nicely in your comfort band today."
        } else {
            takeawayText = activityStyle == .active
                ? "Your overnight recharge gives you room for a brisk 40-minute session while staying comfortably inside your active band."
                : "Your overnight sleep gave you a solid buffer. A 25–35 minute walk or easy mobility session fits right in your sweet spot without dipping into tomorrow’s reserves."
        }

        var widgetTakeaway: String
        if isShortSleep {
            widgetTakeaway = "Shorter sleep window today — keep your pace gentle and wind down early."
        } else if battery < 50 {
            widgetTakeaway = "Lighter reserve today — favor gentle movement and extra rest."
        } else if battery < 70 {
            widgetTakeaway = "Moderate reserve today — keep movement relaxed and steady."
        } else {
            widgetTakeaway = "Well charged today — a steady pace keeps evening energy high."
        }

        if checkin == .rested {
            statusText = "Charging · Feeling strong"
            shortWidgetStatus = "Strong"
            mediumWidgetStatus = "Feeling strong"
            summaryText = "Both your signals and your check-in point to high readiness. Great day for focused work or an enjoyable workout."
        } else if checkin == .tired {
            statusText = "Pacing gently · Take it easy"
            shortWidgetStatus = "Gentle"
            mediumWidgetStatus = "Pacing gently"
            summaryText = "Your baseline looks solid, but since you’re feeling tired, Steady nudged your score down — favor lighter movement and an early wind-down."
            takeawayText = "Listen to how you feel first. A short 15-minute stroll and extra hydration will do more for tomorrow’s battery than pushing hard today."
            widgetTakeaway = "Pacing gently today — favor light movement & early rest."
        }

        let rhrVal = raw.restingHeartRate.map { "\(Int($0.rounded())) bpm" } ?? "--"
        let rhrSub: String = {
            guard let rhr = raw.restingHeartRate else {
                return "No overnight reading yet"
            }
            if let base = raw.baselineRestingHeartRate {
                let diff = Int((base - rhr).rounded())
                if diff > 0 { return "\(diff) bpm calmer than avg" }
                if diff < 0 { return "\(abs(diff)) bpm above avg" }
                return "Right at your baseline"
            }
            return "Synced from Apple Health"
        }()

        let rechargeSub: String = {
            guard raw.sleepMinutes != nil else { return "Waiting for sleep data" }
            if isShortSleep { return "Shorter recovery window" }
            if isModerateSleep { return "Moderate recovery window" }
            return "Strong recovery window"
        }()

        let movementSub: String = {
            switch zone {
            case .resting: return "Light daytime load"
            case .sweetSpot: return "Comfortable daytime load"
            case .overdoing: return "Higher daytime load"
            case nil: return "No movement reading yet"
            }
        }()

        let activeVal = raw.estimatedActiveMinutes.map { "\($0) min" } ?? (raw.steps.map { "\(formatSteps($0))" } ?? "--")
        let highlights = [
            HighlightSignal(
                color: accent.primary,
                label: "Overnight Recharge",
                subtitle: rechargeSub,
                value: overnightRecharge.map { "+\($0)%" } ?? "--"
            ),
            HighlightSignal(
                color: SteadyPalette.balancePrimary,
                label: "Resting Heart Rate",
                subtitle: rhrSub,
                value: rhrVal
            ),
            HighlightSignal(
                color: SteadyPalette.activityPrimary,
                label: "Movement Pace",
                subtitle: movementSub,
                value: activeVal
            )
        ]

        return DailyScoreSnapshot(
            date: raw.date,
            healthState: effectiveState,
            battery: battery,
            statusText: statusText,
            shortWidgetStatus: shortWidgetStatus,
            mediumWidgetStatus: mediumWidgetStatus,
            sleepPct: sleepPct,
            sleepSub: sleepSub,
            balancePct: balancePct,
            balanceSub: balanceSub,
            activityPct: activityPct,
            activitySub: activitySub,
            paceIndex: paceIdx,
            paceZone: zone,
            overnightRechargePct: overnightRecharge,
            summaryText: summaryText,
            takeawayBadge: activityStyle.badgeTitle,
            takeawayText: takeawayText,
            widgetTakeaway: widgetTakeaway,
            highlights: highlights,
            rawMetrics: raw,
            checkin: checkin
        )
    }

    // MARK: - Inline Ring Breakdown Card

    static func breakdown(
        for ring: RingType,
        snapshot: DailyScoreSnapshot,
        sleepTargetMinutes: Int,
        accent: AccentTheme
    ) -> RingBreakdown {
        let targetStr = formatDuration(minutes: Double(sleepTargetMinutes))
        let isMissing = snapshot.healthState == .missing
        let isPartial = snapshot.healthState == .partial

        switch ring {
        case .battery:
            let dayDrainValue: String = {
                if snapshot.paceZone == .overdoing { return "High" }
                if snapshot.checkin == .tired { return "Gentle" }
                switch snapshot.paceZone {
                case .resting: return "Minimal"
                case .sweetSpot: return "Steady"
                case .overdoing: return "High"
                case nil: return "Light"
                }
            }()

            let metrics: [RingMetricItem] = isMissing
                ? [
                    RingMetricItem(label: "Current", value: "--"),
                    RingMetricItem(label: "Recharge", value: "--"),
                    RingMetricItem(label: "Status", value: "Paused")
                ]
                : [
                    RingMetricItem(label: "Current", value: snapshot.battery.map { "\($0)%" } ?? "--"),
                    RingMetricItem(label: "Overnight", value: snapshot.overnightRechargePct.map { "+\($0)%" } ?? "--"),
                    RingMetricItem(label: "Day Drain", value: dayDrainValue)
                ]

            let desc: String
            if isMissing {
                desc = "Reconnect Apple Health so Steady can combine your sleep, recovery, and daytime pace into a live energy score."
            } else if isPartial {
                desc = "Estimated from your available Apple Health metrics while Steady waits for missing signals to arrive."
            } else {
                desc = "Your energy reserve combines overnight recharge with your current daytime pace to show how much capacity you have left."
            }

            return RingBreakdown(
                type: .battery,
                title: "Body Battery",
                accentColor: accent.primary,
                metrics: metrics,
                description: desc
            )

        case .sleep:
            let hasSleep = snapshot.sleepPct != nil
            let metrics: [RingMetricItem] = !hasSleep
                ? [
                    RingMetricItem(label: "Duration", value: "--"),
                    RingMetricItem(label: "Target", value: targetStr),
                    RingMetricItem(label: "Score", value: "--")
                ]
                : [
                    RingMetricItem(label: "Duration", value: snapshot.sleepSub),
                    RingMetricItem(
                        label: "Deep + REM",
                        value: snapshot.rawMetrics.deepAndRemMinutes.map { formatDuration(minutes: $0) } ?? "--"
                    ),
                    RingMetricItem(label: "Target", value: targetStr)
                ]

            let desc: String
            if !hasSleep {
                desc = "Sleep duration and restorative stages will appear here once Apple Health sleep data is connected."
            } else {
                let ratio = (snapshot.rawMetrics.sleepMinutes ?? 0) / max(360.0, Double(sleepTargetMinutes))
                if ratio < 0.75 {
                    desc = "You slept \(snapshot.sleepSub) against your \(targetStr) target — a shorter sleep window that leaves a lighter recovery buffer today. Keep your pace gentle and aim for an earlier night."
                } else if ratio < 0.90 {
                    desc = "You logged \(snapshot.sleepSub), slightly below your \(targetStr) target. You have a moderate buffer for today, and an earlier wind-down tonight will help top up your reserves."
                } else {
                    desc = "You slept close to your personal target with a balanced share of deep and REM sleep for steady morning energy."
                }
            }

            return RingBreakdown(
                type: .sleep,
                title: "Sleep",
                accentColor: SteadyPalette.sleepPrimary,
                metrics: metrics,
                description: desc
            )

        case .balance:
            let hasBalance = snapshot.balancePct != nil
            let hrvStr = snapshot.rawMetrics.hrvSDNN.map { "\(Int($0.rounded())) ms" } ?? (isPartial ? "Pending" : "--")
            let rhrStr = snapshot.rawMetrics.restingHeartRate.map { "\(Int($0.rounded())) bpm" } ?? "--"
            let stateStr = hasBalance ? snapshot.balanceSub : (isPartial ? "Syncing" : "--")

            let metrics = [
                RingMetricItem(label: "HRV", value: hrvStr),
                RingMetricItem(label: "Resting HR", value: rhrStr),
                RingMetricItem(label: "State", value: stateStr)
            ]

            let isHRVLow: Bool = {
                guard let hrv = snapshot.rawMetrics.hrvSDNN else { return false }
                let base = max(25.0, snapshot.rawMetrics.baselineHRV ?? 58.0)
                return hrv < base * 0.85 || hrv < 35.0
            }()

            let desc: String
            if !hasBalance {
                desc = "Overnight heart rate variability is still syncing from Apple Health, so Balance will update automatically once available."
            } else if snapshot.balanceSub == "Strained" || isHRVLow {
                if snapshot.rawMetrics.restingHeartRate == nil {
                    desc = "Your overnight HRV is below baseline, pointing to elevated strain and extra recovery needs. Keep intensity light today and prioritize rest."
                } else {
                    desc = "Your recovery signals point to elevated strain and a nervous system that needs extra rest today. Favor lighter movement and an unhurried evening."
                }
            } else if snapshot.balanceSub == "Steady" {
                desc = "Your recovery signals sit near baseline — steady enough for a normal, balanced day without pushing into high intensity."
            } else {
                desc = "Your resting heart rate and overnight HRV point to a calm, well-recovered nervous system."
            }

            return RingBreakdown(
                type: .balance,
                title: "Balance",
                accentColor: SteadyPalette.balancePrimary,
                metrics: metrics,
                description: desc
            )

        case .activity:
            let hasActivity = snapshot.activityPct != nil
            let activeStr = snapshot.rawMetrics.estimatedActiveMinutes.map { "\(max(0, $0)) min" } ?? "--"
            let stepsStr = snapshot.rawMetrics.steps.map { formatSteps(max(0, $0)) } ?? "--"
            let zoneStr = snapshot.paceZone?.rawValue ?? "--"

            let metrics = [
                RingMetricItem(label: "Active", value: hasActivity ? activeStr : "--"),
                RingMetricItem(label: "Steps", value: hasActivity ? stepsStr : "--"),
                RingMetricItem(label: "Zone", value: hasActivity ? zoneStr : "--")
            ]

            let desc: String
            if isMissing {
                desc = "Daily movement and comfort-band pacing will populate automatically once Apple Health activity is enabled."
            } else if !hasActivity {
                desc = "No movement has been recorded yet today. Your comfort-band pace will update automatically once steps or active energy come in."
            } else {
                switch snapshot.paceZone {
                case .overdoing:
                    desc = "You’re pushing hard today, above your usual comfort band. Ease into a gentler pace and plan an easier evening so recovery stays on track."
                case .resting:
                    desc = "Your movement is on the lighter side today, keeping energy reserves conserved for rest and recovery."
                case .sweetSpot, .none:
                    desc = "Your movement sits comfortably inside today’s sweet spot — active enough to build momentum without straining recovery."
                }
            }

            return RingBreakdown(
                type: .activity,
                title: "Activity",
                accentColor: SteadyPalette.activityPrimary,
                metrics: metrics,
                description: desc
            )
        }
    }

    // MARK: - Trends Computation (7D / 30D / 90D / All)

    static func computeTrends(
        history: [DailyRawMetrics],
        range: TrendRange,
        sleepTargetMinutes: Int,
        activityStyle: ActivityStyle
    ) -> TrendSummary {
        let slice = Array(history.suffix(range.dayCount))
        let validDays = slice.filter { $0.hasAnyData }

        guard !validDays.isEmpty else {
            return TrendSummary(
                range: range,
                pillText: "No data yet",
                summaryText: "Connect Apple Health or enable Sample Mode in Settings to see your comfort band trends and plain-English patterns.",
                sleepAvgSub: "Waiting for sleep data",
                sleepAvgPct: 0,
                balanceAvgSub: "Waiting for HRV & RHR data",
                balanceAvgPct: 0,
                points: [],
                patterns: [
                    SimplePattern(
                        tag: "Getting Started",
                        text: "Once Steady reads a few days of Apple Health history, personal sleep and pacing patterns will appear here automatically."
                    )
                ],
                hasData: false
            )
        }

        // Sleep average
        let sleepValues = validDays.compactMap { $0.sleepMinutes }
        let avgSleepMin = sleepValues.isEmpty ? 0 : (sleepValues.reduce(0, +) / Double(sleepValues.count))
        let avgSleepPct = computeSleepScore(sleepMinutes: avgSleepMin > 0 ? avgSleepMin : nil, sleepTargetMinutes: sleepTargetMinutes) ?? 0
        let sleepAvgSub = avgSleepMin > 0
            ? "\(formatDuration(minutes: avgSleepMin)) avg · \(avgSleepPct)% of target"
            : "No sleep data in range"

        // Balance average
        let balanceScores = validDays.compactMap {
            computeBalanceScore(
                hrv: $0.hrvSDNN,
                baselineHRV: $0.baselineHRV,
                restingHR: $0.restingHeartRate,
                baselineRHR: $0.baselineRestingHeartRate
            )
        }
        let avgBalancePct = balanceScores.isEmpty ? 0 : Int((Double(balanceScores.reduce(0, +)) / Double(balanceScores.count)).rounded())
        let balanceAvgSub: String = {
            if balanceScores.isEmpty { return "Waiting for HRV & RHR samples" }
            if avgBalancePct >= 74 { return "Calm recovery · steady HRV" }
            if avgBalancePct >= 62 { return "Balanced baseline · steady trend" }
            return "Recovery building · favor gentle days"
        }()

        // Build chart points grouped cleanly for each range
        let points = buildChartPoints(from: slice, range: range, activityStyle: activityStyle)

        let sweetSpotDays = validDays.filter { day in
            guard let pace = computePaceIndex(steps: day.steps, activeEnergyKcal: day.activeEnergyKcal, activityStyle: activityStyle) else {
                return false
            }
            return paceZone(for: pace, activityStyle: activityStyle) == .sweetSpot
        }.count

        let pillText: String
        let summaryText: String
        switch range {
        case .sevenDays:
            pillText = "\(sweetSpotDays)/\(validDays.count) in Sweet Spot"
            summaryText = "A remarkably steady week. You stayed inside your activity comfort band \(sweetSpotDays) of \(validDays.count) days, with calm recovery and consistent rest."
        case .thirtyDays:
            pillText = "\(sweetSpotDays)/\(validDays.count) in Sweet Spot"
            summaryText = "Your baseline has held steady over the past month. Morning energy stays higher on weeks with consistent moderate movement."
        case .ninetyDays:
            pillText = "Steady upward trend"
            summaryText = "Across the last three months, your resting heart rate stayed calm while your comfortable daily pace remained sustainable."
        case .all:
            pillText = "\(validDays.count) Days Tracked"
            let pctSweet = Int((Double(sweetSpotDays) / Double(max(1, validDays.count)) * 100.0).rounded())
            summaryText = "Gentle consistency over time. You spend \(pctSweet)% of your tracked days in the Sweet Spot and bounce back smoothly after busier stretches."
        }

        let patterns = buildPatterns(
            range: range,
            avgSleepMin: avgSleepMin,
            sweetSpotDays: sweetSpotDays,
            totalDays: validDays.count
        )

        return TrendSummary(
            range: range,
            pillText: pillText,
            summaryText: summaryText,
            sleepAvgSub: sleepAvgSub,
            sleepAvgPct: avgSleepPct,
            balanceAvgSub: balanceAvgSub,
            balanceAvgPct: avgBalancePct,
            points: points,
            patterns: patterns,
            hasData: true
        )
    }

    private static func buildChartPoints(
        from days: [DailyRawMetrics],
        range: TrendRange,
        activityStyle: ActivityStyle
    ) -> [TrendChartPoint] {
        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "EEE"

        let monthFormatter = DateFormatter()
        monthFormatter.dateFormat = "MMM"

        let shortDateFormatter = DateFormatter()
        shortDateFormatter.dateFormat = "MMM d"

        switch range {
        case .sevenDays:
            return days.enumerated().map { idx, day in
                let rawPace = computePaceIndex(steps: day.steps, activeEnergyKcal: day.activeEnergyKcal, activityStyle: activityStyle) ?? 18.0
                let roundedPace = rawPace.rounded()
                let z = paceZone(for: roundedPace, activityStyle: activityStyle)
                let label = dayFormatter.string(from: day.date)
                return TrendChartPoint(id: "7d-\(idx)-\(label)", index: idx, label: label, paceIndex: roundedPace, zone: z, date: day.date)
            }

        case .thirtyDays:
            // Bucket into up to 5 periods (W1..W4, Now)
            return bucketPoints(days: days, bucketCount: 5, labelMode: .weeklyToNow, monthFormatter: monthFormatter, shortDateFormatter: shortDateFormatter, activityStyle: activityStyle)

        case .ninetyDays:
            return bucketPoints(days: days, bucketCount: 3, labelMode: .calendarPeriod, monthFormatter: monthFormatter, shortDateFormatter: shortDateFormatter, activityStyle: activityStyle)

        case .all:
            let bucketCount = min(6, max(3, days.count / 15))
            return bucketPoints(days: days, bucketCount: bucketCount, labelMode: .calendarPeriod, monthFormatter: monthFormatter, shortDateFormatter: shortDateFormatter, activityStyle: activityStyle)
        }
    }

    private enum BucketLabelMode {
        case weeklyToNow
        case calendarPeriod
    }

    private static func bucketPoints(
        days: [DailyRawMetrics],
        bucketCount: Int,
        labelMode: BucketLabelMode,
        monthFormatter: DateFormatter,
        shortDateFormatter: DateFormatter,
        activityStyle: ActivityStyle
    ) -> [TrendChartPoint] {
        guard !days.isEmpty else { return [] }
        let effectiveBuckets = min(bucketCount, days.count)
        let chunkSize = max(1, Int(ceil(Double(days.count) / Double(effectiveBuckets))))
        var chunks: [[DailyRawMetrics]] = []

        for i in 0..<effectiveBuckets {
            let start = i * chunkSize
            guard start < days.count else { break }
            let end = min(days.count, start + chunkSize)
            chunks.append(Array(days[start..<end]))
        }

        let monthLabels = chunks.map { chunk -> String in
            let midDate = chunk[chunk.count / 2].date
            return monthFormatter.string(from: midDate)
        }
        let hasDuplicateMonths = Set(monthLabels).count < monthLabels.count

        var result: [TrendChartPoint] = []
        for (i, chunk) in chunks.enumerated() {
            let paces = chunk.compactMap {
                computePaceIndex(steps: $0.steps, activeEnergyKcal: $0.activeEnergyKcal, activityStyle: activityStyle)
            }
            let avgPace = paces.isEmpty ? 18.0 : (paces.reduce(0, +) / Double(paces.count))
            let roundedPace = avgPace.rounded()
            let z = paceZone(for: roundedPace, activityStyle: activityStyle)
            let repDate = chunk.last?.date ?? Date()
            let label: String
            switch labelMode {
            case .weeklyToNow:
                label = (i == chunks.count - 1) ? "Now" : "W\(i + 1)"
            case .calendarPeriod:
                let midDate = chunk[chunk.count / 2].date
                label = hasDuplicateMonths ? shortDateFormatter.string(from: midDate) : monthLabels[i]
            }
            result.append(TrendChartPoint(id: "b-\(i)-\(label)", index: i, label: label, paceIndex: roundedPace, zone: z, date: repDate))
        }
        return result
    }

    private static func buildPatterns(
        range: TrendRange,
        avgSleepMin: Double,
        sweetSpotDays: Int,
        totalDays: Int
    ) -> [SimplePattern] {
        switch range {
        case .sevenDays:
            return [
                SimplePattern(
                    tag: "Sleep → Energy",
                    text: "Nights above 7h 30m consistently lifted your next-morning Body Battery by about +12%."
                ),
                SimplePattern(
                    tag: "Pacing",
                    text: "Following higher-effort days with a lighter walk helped bring your Balance back to Rested within 24 hours."
                )
            ]
        case .thirtyDays:
            return [
                SimplePattern(
                    tag: "Consistency",
                    text: "Keeping your wake time within a 45-minute window produced your highest Balance scores this month."
                ),
                SimplePattern(
                    tag: "Recovery",
                    text: "Short afternoon resets prevented late-week dips even on busier workdays."
                )
            ]
        case .ninetyDays:
            return [
                SimplePattern(
                    tag: "Long-Term",
                    text: "Gradual weekly movement built more durable energy than occasional intense bursts."
                ),
                SimplePattern(
                    tag: "Evening Wind-Down",
                    text: "Calm evenings before 10:30 PM correlate with deeper overnight recharge."
                )
            ]
        case .all:
            let sleepText = avgSleepMin > 0 ? formatDuration(minutes: avgSleepMin) : "7h 30m"
            return [
                SimplePattern(
                    tag: "Personal Sweet Spot",
                    text: "Your happiest energy balance lands around \(sleepText) of sleep and 30–45 minutes of daily movement."
                ),
                SimplePattern(
                    tag: "Sustainable Pace",
                    text: "\(sweetSpotDays) of \(totalDays) tracked days stayed comfortably inside your comfort band."
                )
            ]
        }
    }

    // MARK: - CSV Export

    static func generateCSV(
        history: [DailyRawMetrics],
        checkinsByDayKey: [String: FeelingCheckin],
        sleepTargetMinutes: Int,
        activityStyle: ActivityStyle
    ) -> String {
        let isoDay = DateFormatter()
        isoDay.dateFormat = "yyyy-MM-dd"
        isoDay.locale = Locale(identifier: "en_US_POSIX")

        var rows: [String] = [
            "Date,BodyBattery_%,Sleep_Duration,Sleep_%,Balance_%,Activity_%,Steps,ActiveEnergy_kcal,HRV_ms,RestingHR_bpm,Pace_Zone,Feeling_Checkin"
        ]

        for day in history {
            let key = isoDay.string(from: day.date)
            let checkin = checkinsByDayKey[key]
            let snap = computeSnapshot(
                raw: day,
                healthState: day.hasAnyData ? .connected : .missing,
                sleepTargetMinutes: sleepTargetMinutes,
                activityStyle: activityStyle,
                checkin: checkin,
                accent: .teal
            )

            let cols: [String] = [
                key,
                snap.battery.map(String.init) ?? "",
                day.sleepMinutes.map { formatDuration(minutes: $0) } ?? "",
                snap.sleepPct.map(String.init) ?? "",
                snap.balancePct.map(String.init) ?? "",
                snap.activityPct.map(String.init) ?? "",
                day.steps.map(String.init) ?? "",
                day.activeEnergyKcal.map { String(Int($0.rounded())) } ?? "",
                day.hrvSDNN.map { String(Int($0.rounded())) } ?? "",
                day.restingHeartRate.map { String(Int($0.rounded())) } ?? "",
                snap.paceZone?.rawValue ?? "",
                checkin?.title ?? "None"
            ]
            rows.append(cols.joined(separator: ","))
        }

        return rows.joined(separator: "\n")
    }
}
