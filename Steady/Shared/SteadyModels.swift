import Foundation
import Security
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

enum WidgetSnapshotSource: String, Codable, Equatable {
    case live = "live"
    case appGroup = "appGroup"
    case localCacheStale = "local-cache/stale"

    var displayLabel: String {
        rawValue
    }
}

struct WidgetSnapshot: Codable, Equatable {
    let updatedAt: Date
    let fetchedAt: Date
    let isStale: Bool
    let source: WidgetSnapshotSource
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

    init(
        updatedAt: Date,
        fetchedAt: Date? = nil,
        isStale: Bool = false,
        source: WidgetSnapshotSource = .live,
        dateLabel: String,
        shortDateLabel: String,
        healthState: HealthConnectionState,
        accentTheme: AccentTheme,
        appearanceMode: AppearanceMode,
        battery: Int?,
        statusText: String,
        shortStatus: String,
        mediumStatus: String,
        sleepPct: Int?,
        balancePct: Int?,
        activityPct: Int?,
        widgetTakeaway: String
    ) {
        self.updatedAt = updatedAt
        self.fetchedAt = fetchedAt ?? updatedAt
        self.isStale = isStale
        self.source = source
        self.dateLabel = dateLabel
        self.shortDateLabel = shortDateLabel
        self.healthState = healthState
        self.accentTheme = accentTheme
        self.appearanceMode = appearanceMode
        self.battery = battery
        self.statusText = statusText
        self.shortStatus = shortStatus
        self.mediumStatus = mediumStatus
        self.sleepPct = sleepPct
        self.balancePct = balancePct
        self.activityPct = activityPct
        self.widgetTakeaway = widgetTakeaway
    }

    enum CodingKeys: String, CodingKey {
        case updatedAt, fetchedAt, isStale, source
        case dateLabel, shortDateLabel, healthState
        case accentTheme, appearanceMode, battery
        case statusText, shortStatus, mediumStatus
        case sleepPct, balancePct, activityPct, widgetTakeaway
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        let fetchedAt = try container.decodeIfPresent(Date.self, forKey: .fetchedAt) ?? updatedAt
        let isSameDay = Calendar.current.isDate(fetchedAt, inSameDayAs: Date())
        let isStale = try container.decodeIfPresent(Bool.self, forKey: .isStale) ?? !isSameDay
        let source = try container.decodeIfPresent(WidgetSnapshotSource.self, forKey: .source) ?? .localCacheStale

        self.updatedAt = updatedAt
        self.fetchedAt = fetchedAt
        self.isStale = isStale
        self.source = source
        self.dateLabel = try container.decode(String.self, forKey: .dateLabel)
        self.shortDateLabel = try container.decode(String.self, forKey: .shortDateLabel)
        self.healthState = try container.decode(HealthConnectionState.self, forKey: .healthState)
        self.accentTheme = try container.decode(AccentTheme.self, forKey: .accentTheme)
        self.appearanceMode = try container.decode(AppearanceMode.self, forKey: .appearanceMode)
        self.battery = try container.decodeIfPresent(Int.self, forKey: .battery)
        self.statusText = try container.decode(String.self, forKey: .statusText)
        self.shortStatus = try container.decode(String.self, forKey: .shortStatus)
        self.mediumStatus = try container.decode(String.self, forKey: .mediumStatus)
        self.sleepPct = try container.decodeIfPresent(Int.self, forKey: .sleepPct)
        self.balancePct = try container.decodeIfPresent(Int.self, forKey: .balancePct)
        self.activityPct = try container.decodeIfPresent(Int.self, forKey: .activityPct)
        self.widgetTakeaway = try container.decode(String.self, forKey: .widgetTakeaway)
    }

    func withMetadata(isStale: Bool, source: WidgetSnapshotSource) -> WidgetSnapshot {
        WidgetSnapshot(
            updatedAt: updatedAt,
            fetchedAt: fetchedAt,
            isStale: isStale,
            source: source,
            dateLabel: dateLabel,
            shortDateLabel: shortDateLabel,
            healthState: healthState,
            accentTheme: accentTheme,
            appearanceMode: appearanceMode,
            battery: battery,
            statusText: statusText,
            shortStatus: shortStatus,
            mediumStatus: mediumStatus,
            sleepPct: sleepPct,
            balancePct: balancePct,
            activityPct: activityPct,
            widgetTakeaway: widgetTakeaway
        )
    }

    /// Used strictly for WidgetKit gallery previews (`context.isPreview == true`) and Xcode Previews.
    static var previewPlaceholder: WidgetSnapshot {
        WidgetSnapshot(
            updatedAt: Date(),
            fetchedAt: Date(),
            isStale: false,
            source: .live,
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
            fetchedAt: Date(),
            isStale: true,
            source: .localCacheStale,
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

// MARK: - Shared App Group Store (with graceful sideload & Keychain fallback)

enum SharedSnapshotStore {
    static let appGroupID = "group.com.bigdaddycool74.Steady"
    static let snapshotKey = "steady.widget.snapshot.v1"
    private static let fileName = "steady_widget_snapshot.json"
    private static let keychainService = "com.bigdaddycool74.Steady.widgetSnapshot"
    private static let keychainAccount = "steady.widget.snapshot.v1"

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

    /// Resolves candidate App Group identifiers dynamically so re-signed / sideloaded builds
    /// (AltStore, SideStore, FlareStore, Sideloadly, or custom team prefixes) share the exact same container.
    static var resolvedAppGroupIDs: [String] {
        var ids: [String] = []

        if let altGroups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] {
            ids.append(contentsOf: altGroups)
        }
        if let infoGroups = Bundle.main.object(forInfoDictionaryKey: "AppGroups") as? [String] {
            ids.append(contentsOf: infoGroups)
        }
        if let explicitGroup = Bundle.main.object(forInfoDictionaryKey: "SteadyAppGroupID") as? String,
           !explicitGroup.isEmpty {
            ids.append(explicitGroup)
        }

        if let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty {
            let hostBundleID: String
            if bundleID.hasSuffix(".widgets") {
                hostBundleID = String(bundleID.dropLast(".widgets".count))
            } else if bundleID.hasSuffix(".widget") {
                hostBundleID = String(bundleID.dropLast(".widget".count))
            } else {
                hostBundleID = bundleID
            }
            if !hostBundleID.isEmpty {
                ids.append("group.\(hostBundleID)")
            }
        }

        ids.append(appGroupID)

        var seen = Set<String>()
        return ids.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Maximum age (seconds) before a cached snapshot is treated as stale for retry cadence.
    static let maxFreshAge: TimeInterval = 30 * 60

    @discardableResult
    static func save(_ snapshot: WidgetSnapshot) -> Bool {
        // Guard against bad/empty background reads overwriting valid cached values
        if snapshot.battery == nil || snapshot.healthState == .missing {
            let existing = loadExistingBestCandidate()
            if let existing, existing.battery != nil, existing.healthState != .missing {
                return false
            }
        }

        guard let data = try? encoder.encode(snapshot) else { return false }

        // 1. Write atomically to every accessible App Group container JSON file + group UserDefaults
        for groupID in resolvedAppGroupIDs {
            if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
                let fileURL = containerURL.appendingPathComponent(fileName)
                try? FileManager.default.createDirectory(
                    at: containerURL,
                    withIntermediateDirectories: true,
                    attributes: nil
                )
                try? data.write(to: fileURL, options: [.atomic])
            }

            if let groupDefaults = UserDefaults(suiteName: groupID) {
                groupDefaults.set(data, forKey: snapshotKey)
                groupDefaults.synchronize()
            }
        }

        // 2. Write to shared Keychain item (works across app & widget even when App Groups are stripped/re-signed)
        saveToKeychain(data: data)

        // 3. Mirror to standard UserDefaults as local fallback
        UserDefaults.standard.set(data, forKey: snapshotKey)
        UserDefaults.standard.synchronize()
        return true
    }

    /// Loads the freshest available snapshot across storage layers:
    /// 1. Fresh App Group container/UserDefaults (`source = .appGroup`, `isStale = false`)
    /// 2. Best fallback from stale App Group, Keychain, or standard UserDefaults (`source = .localCacheStale`, `isStale = true`)
    /// 3. Honest `.awaitingSync` placeholder if nothing valid exists (`source = .localCacheStale`, `isStale = true`)
    static func load(referenceDate: Date = Date()) -> WidgetSnapshot {
        let appGroupCandidates = loadAppGroupCandidates()

        // Prefer a fresh App Group snapshot with real data before falling back to local caches
        if let newestAppGroup = selectBest(from: appGroupCandidates) {
            let isFreshDay = Calendar.current.isDate(newestAppGroup.fetchedAt, inSameDayAs: referenceDate)
            let isWithinAge = referenceDate.timeIntervalSince(newestAppGroup.fetchedAt) <= maxFreshAge
            let isFresh = !newestAppGroup.isStale
                && newestAppGroup.battery != nil
                && isFreshDay
                && isWithinAge

            if isFresh {
                return newestAppGroup.withMetadata(isStale: false, source: .appGroup)
            }
        }

        // Fallback layers: Keychain and standard UserDefaults (+ any stale App Group candidate)
        var fallbackCandidates = appGroupCandidates
        for data in loadAllFromKeychain() {
            if let decoded = decodeSnapshot(from: data) {
                fallbackCandidates.append(decoded)
            }
        }
        if let data = UserDefaults.standard.data(forKey: snapshotKey),
           let decoded = decodeSnapshot(from: data) {
            fallbackCandidates.append(decoded)
        }

        if let bestFallback = selectBest(from: fallbackCandidates) {
            return bestFallback.withMetadata(isStale: true, source: .localCacheStale)
        }

        // Never fall back to fake 78% / 82 / 76 / 64 numbers in a live widget
        return .awaitingSync
    }

    private static func loadAppGroupCandidates() -> [WidgetSnapshot] {
        var candidates: [WidgetSnapshot] = []
        for groupID in resolvedAppGroupIDs {
            if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
                let fileURL = containerURL.appendingPathComponent(fileName)
                if let data = try? Data(contentsOf: fileURL),
                   let decoded = decodeSnapshot(from: data) {
                    candidates.append(decoded)
                }
            }

            if let groupDefaults = UserDefaults(suiteName: groupID) {
                groupDefaults.synchronize()
                if let data = groupDefaults.data(forKey: snapshotKey),
                   let decoded = decodeSnapshot(from: data) {
                    candidates.append(decoded)
                }
            }
        }
        return candidates
    }

    private static func loadExistingBestCandidate() -> WidgetSnapshot? {
        var candidates = loadAppGroupCandidates()
        for data in loadAllFromKeychain() {
            if let decoded = decodeSnapshot(from: data) {
                candidates.append(decoded)
            }
        }
        if let data = UserDefaults.standard.data(forKey: snapshotKey),
           let decoded = decodeSnapshot(from: data) {
            candidates.append(decoded)
        }
        return selectBest(from: candidates)
    }

    private static func selectBest(from candidates: [WidgetSnapshot]) -> WidgetSnapshot? {
        candidates.max { lhs, rhs in
            let delta = rhs.fetchedAt.timeIntervalSince(lhs.fetchedAt)
            if abs(delta) < 1.0 {
                if (lhs.battery == nil) != (rhs.battery == nil) {
                    return lhs.battery == nil && rhs.battery != nil
                }
                return lhs.updatedAt < rhs.updatedAt
            }
            return lhs.fetchedAt < rhs.fetchedAt
        }
    }

    private static func saveToKeychain(data: Data) {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]

        let updateAttributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, updateAttributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            _ = SecItemAdd(addQuery as CFDictionary, nil)
        } else if updateStatus != errSecSuccess {
            SecItemDelete(baseQuery as CFDictionary)
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            _ = SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    private static func loadAllFromKeychain() -> [Data] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let result else { return [] }

        if let items = result as? [Data] {
            return items
        }
        if let single = result as? Data {
            return [single]
        }
        return []
    }

    private static func decodeSnapshot(from data: Data) -> WidgetSnapshot? {
        if let isoDecoded = try? decoder.decode(WidgetSnapshot.self, from: data) {
            return isoDecoded
        }
        // Backwards-compatible decode for any previously saved default-date snapshots
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}
