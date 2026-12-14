import Foundation
import SwiftUI

// MARK: - Core Enums

enum FeelingCheckin: String, CaseIterable, Identifiable, Codable {
    case rested
    case steady
    case tired

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rested: return "Rested"
        case .steady: return "Steady"
        case .tired: return "Tired"
        }
    }

    var nudgeLabel: String {
        switch self {
        case .rested: return "+4% nudge"
        case .steady: return "Baseline"
        case .tired: return "-6% nudge"
        }
    }

    var batteryDelta: Int {
        switch self {
        case .rested: return 4
        case .steady: return 0
        case .tired: return -6
        }
    }
}

enum ActivityStyle: String, CaseIterable, Identifiable, Codable {
    case gentle
    case active

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gentle: return "Gentle / Balanced"
        case .active: return "Active"
        }
    }

    var badgeTitle: String {
        switch self {
        case .gentle: return "Gentle Pace"
        case .active: return "Active Style"
        }
    }

    /// Lower bound of the Sweet Spot pace index (0...100)
    var sweetSpotLow: Double {
        switch self {
        case .gentle: return 36
        case .active: return 42
        }
    }

    /// Upper bound of the Sweet Spot pace index (0...100)
    var sweetSpotHigh: Double {
        switch self {
        case .gentle: return 70
        case .active: return 76
        }
    }

    /// Target daily active energy (kcal) for 100% comfort pace midpoint
    var referenceActiveEnergy: Double {
        switch self {
        case .gentle: return 420
        case .active: return 620
        }
    }

    /// Target daily steps for comfort pace reference
    var referenceSteps: Double {
        switch self {
        case .gentle: return 7500
        case .active: return 10500
        }
    }
}

enum HealthConnectionState: String, Codable, Equatable {
    case connected
    case partial
    case missing
    case sample

    var pillTitle: String {
        switch self {
        case .connected: return "Apple Health Connected"
        case .partial: return "Partial Health Data"
        case .missing: return "Missing Health Data"
        case .sample: return "Sample Mode"
        }
    }

    var settingsBadge: String {
        switch self {
        case .connected: return "Connected"
        case .partial: return "Partial"
        case .missing: return "Missing Data"
        case .sample: return "Sample Mode"
        }
    }

    var dotColor: Color {
        switch self {
        case .connected: return SteadyPalette.connectedTeal
        case .partial: return SteadyPalette.partialAmber
        case .missing: return SteadyPalette.missingGray
        case .sample: return SteadyPalette.sleepPrimary
        }
    }
}

enum PaceZone: String, Codable, Equatable {
    case resting = "Resting"
    case sweetSpot = "Sweet Spot"
    case overdoing = "Overdoing"

    var shortSub: String {
        switch self {
        case .resting: return "Resting"
        case .sweetSpot: return "In sweet spot"
        case .overdoing: return "Overdoing"
        }
    }

    func color(accent: AccentTheme) -> Color {
        switch self {
        case .resting: return SteadyPalette.restingGray
        case .sweetSpot: return accent.primary
        case .overdoing: return SteadyPalette.overdoingCoral
        }
    }
}

enum TrendRange: String, CaseIterable, Identifiable {
    case sevenDays = "7D"
    case thirtyDays = "30D"
    case ninetyDays = "90D"
    case all = "All"

    var id: String { rawValue }

    var headerBadge: String {
        switch self {
        case .sevenDays: return "Last 7 Days"
        case .thirtyDays: return "Last 30 Days"
        case .ninetyDays: return "Last 90 Days"
        case .all: return "All Time"
        }
    }

    var summaryTitle: String {
        switch self {
        case .sevenDays: return "This Week at a Glance"
        case .thirtyDays: return "30-Day Rhythm"
        case .ninetyDays: return "Seasonal Overview"
        case .all: return "Your Steady Journey"
        }
    }

    var avgLabel: String {
        "\(rawValue) avg"
    }

    var dayCount: Int {
        switch self {
        case .sevenDays: return 7
        case .thirtyDays: return 30
        case .ninetyDays: return 90
        case .all: return 180
        }
    }
}

enum RingType: String, CaseIterable, Identifiable {
    case battery
    case sleep
    case balance
    case activity

    var id: String { rawValue }
}

// MARK: - Raw Health Metrics (Per Day)

struct DailyRawMetrics: Codable, Identifiable, Equatable {
    let date: Date
    let sleepMinutes: Double?
    let deepAndRemMinutes: Double?
    let restingHeartRate: Double?
    let baselineRestingHeartRate: Double?
    let hrvSDNN: Double?
    let baselineHRV: Double?
    let steps: Int?
    let activeEnergyKcal: Double?
    let estimatedActiveMinutes: Int?

    var id: Date { date }

    var hasAnyData: Bool {
        sleepMinutes != nil || restingHeartRate != nil || hrvSDNN != nil || steps != nil || activeEnergyKcal != nil
    }

    var hasSleep: Bool {
        if let sleepMinutes, sleepMinutes > 0 { return true }
        return false
    }

    var hasBalance: Bool {
        hrvSDNN != nil || restingHeartRate != nil
    }

    var hasActivity: Bool {
        (steps ?? 0) > 0 || (activeEnergyKcal ?? 0) > 0
    }
}

// MARK: - Breakdown & Highlight Models

struct RingMetricItem: Identifiable, Equatable {
    let id = UUID()
    let label: String
    let value: String
}

struct RingBreakdown: Equatable {
    let type: RingType
    let title: String
    let accentColor: Color
    let metrics: [RingMetricItem]
    let description: String
}

struct HighlightSignal: Identifiable, Equatable {
    let id = UUID()
    let color: Color
    let label: String
    let subtitle: String
    let value: String
}

struct SimplePattern: Identifiable, Equatable {
    let id = UUID()
    let tag: String
    let text: String
}

// MARK: - Computed Daily Score Snapshot

struct DailyScoreSnapshot: Equatable {
    let date: Date
    let healthState: HealthConnectionState
    let battery: Int?
    let statusText: String
    let shortWidgetStatus: String
    let mediumWidgetStatus: String

    let sleepPct: Int?
    let sleepSub: String
    let balancePct: Int?
    let balanceSub: String
    let activityPct: Int?
    let activitySub: String
    let paceIndex: Double?
    let paceZone: PaceZone?

    let overnightRechargePct: Int?
    let summaryText: String
    let takeawayBadge: String
    let takeawayText: String
    let widgetTakeaway: String
    let highlights: [HighlightSignal]
    let rawMetrics: DailyRawMetrics
    let checkin: FeelingCheckin?
}

// MARK: - Trend Chart Point & Summary

struct TrendChartPoint: Identifiable, Equatable {
    let id: String
    let index: Int
    let label: String
    let paceIndex: Double
    let zone: PaceZone
    let date: Date
}

struct TrendSummary: Equatable {
    let range: TrendRange
    let pillText: String
    let summaryText: String
    let sleepAvgSub: String
    let sleepAvgPct: Int
    let balanceAvgSub: String
    let balanceAvgPct: Int
    let points: [TrendChartPoint]
    let patterns: [SimplePattern]
    let hasData: Bool
}

// MARK: - Shared Widget Snapshot (App Group)

struct WidgetSnapshot: Codable, Equatable {
    let updatedAt: Date
    let dateLabel: String
    let shortDateLabel: String
    let healthState: HealthConnectionState
    let accentTheme: AccentTheme
    let appearanceMode: AppearanceMode
    let battery: Int?
    let statusText: String
    let shortStatus: String
    let mediumStatus: String
    let sleepPct: Int?
    let balancePct: Int?
    let activityPct: Int?
    let widgetTakeaway: String

    /// Used strictly for WidgetKit gallery previews (`context.isPreview == true`) and Xcode Previews.
    static var previewPlaceholder: WidgetSnapshot {
        WidgetSnapshot(
            updatedAt: Date(),
            dateLabel: Self.formatFullDate(Date()),
            shortDateLabel: Self.formatShortDate(Date()),
            healthState: .connected,
            accentTheme: .teal,
            appearanceMode: .night,
            battery: 78,
            statusText: "Charging · Good baseline",
            shortStatus: "Charging",
            mediumStatus: "Good baseline",
            sleepPct: 82,
            balancePct: 76,
            activityPct: 64,
            widgetTakeaway: "Well charged today — a steady pace keeps evening energy high."
        )
    }

    /// Honest empty state used when no live snapshot has been written yet or App Group sync is unavailable.
    /// Never displays fake 78% / 82 / 76 / 64 numbers in live widgets.
    static var awaitingSync: WidgetSnapshot {
        WidgetSnapshot(
            updatedAt: Date(),
            dateLabel: Self.formatFullDate(Date()),
            shortDateLabel: Self.formatShortDate(Date()),
            healthState: .missing,
            accentTheme: .teal,
            appearanceMode: .night,
            battery: nil,
            statusText: "Open Steady to sync",
            shortStatus: "Syncing",
            mediumStatus: "Open Steady",
            sleepPct: nil,
            balancePct: nil,
            activityPct: nil,
            widgetTakeaway: "Open Steady to sync your latest Body Battery and Apple Health data."
        )
    }

    static var placeholder: WidgetSnapshot {
        previewPlaceholder
    }

    static func formatShortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, MMM d"
        return formatter.string(from: date)
    }

    static func formatFullDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMMM d"
        return formatter.string(from: date)
    }
}

// MARK: - Shared App Group Store (with graceful sideload fallback)

enum SharedSnapshotStore {
    static let appGroupID = "group.com.bigdaddycool74.Steady"
    static let snapshotKey = "steady.widget.snapshot.v1"
    private static let fileName = "steady_widget_snapshot.json"

    private static var encoder: JSONEncoder {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return enc
    }

    private static var decoder: JSONDecoder {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }

    static func save(_ snapshot: WidgetSnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }

        // 1. Write to App Group container JSON file (most reliable across app & widget processes)
        if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            let fileURL = containerURL.appendingPathComponent(fileName)
            try? data.write(to: fileURL, options: [.atomic])
        }

        // 2. Write to App Group UserDefaults if available
        if let groupDefaults = UserDefaults(suiteName: appGroupID) {
            groupDefaults.set(data, forKey: snapshotKey)
            groupDefaults.synchronize()
        }

        // 3. Mirror to standard UserDefaults as fallback when App Group entitlements are absent
        UserDefaults.standard.set(data, forKey: snapshotKey)
        UserDefaults.standard.synchronize()
    }

    static func load() -> WidgetSnapshot {
        var candidates: [WidgetSnapshot] = []

        // 1. App Group container JSON file
        if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            let fileURL = containerURL.appendingPathComponent(fileName)
            if let data = try? Data(contentsOf: fileURL),
               let decoded = decodeSnapshot(from: data) {
                candidates.append(decoded)
            }
        }

        // 2. App Group UserDefaults
        if let groupDefaults = UserDefaults(suiteName: appGroupID) {
            groupDefaults.synchronize()
            if let data = groupDefaults.data(forKey: snapshotKey),
               let decoded = decodeSnapshot(from: data) {
                candidates.append(decoded)
            }
        }

        // 3. Local standard UserDefaults fallback
        if let data = UserDefaults.standard.data(forKey: snapshotKey),
           let decoded = decodeSnapshot(from: data) {
            candidates.append(decoded)
        }

        // Pick the newest valid snapshot across all storage layers
        if let newest = candidates.max(by: { $0.updatedAt < $1.updatedAt }) {
            return newest
        }

        // Never fall back to fake 78% / 82 / 76 / 64 numbers in a live widget
        return .awaitingSync
    }

    private static func decodeSnapshot(from data: Data) -> WidgetSnapshot? {
        if let isoDecoded = try? decoder.decode(WidgetSnapshot.self, from: data) {
            return isoDecoded
        }
        // Backwards-compatible decode for any previously saved default-date snapshots
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}
