import Foundation
import SwiftUI
import WidgetKit

/// Central ObservableObject managing HealthKit sync, preferences, daily check-ins,
/// computed scores, CSV export, and App Group widget timeline reloads.
@MainActor
final class SteadyStore: ObservableObject {
    // MARK: - User Preferences (Persisted)

    @Published var appearanceMode: AppearanceMode {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: Keys.appearance)
            syncWidgetSnapshot()
        }
    }

    @Published var accentTheme: AccentTheme {
        didSet {
            defaults.set(accentTheme.rawValue, forKey: Keys.accent)
            recomputeAll()
        }
    }

    @Published var sleepTargetMinutes: Int {
        didSet {
            let clamped = max(390, min(570, sleepTargetMinutes))
            if clamped != sleepTargetMinutes {
                sleepTargetMinutes = clamped
                return
            }
            defaults.set(sleepTargetMinutes, forKey: Keys.sleepTarget)
            recomputeAll()
        }
    }

    @Published var activityStyle: ActivityStyle {
        didSet {
            defaults.set(activityStyle.rawValue, forKey: Keys.activityStyle)
            recomputeAll()
        }
    }

    @Published var useSampleMode: Bool {
        didSet {
            defaults.set(useSampleMode, forKey: Keys.sampleMode)
            Task { await refreshHealthData(requestAuthorizationIfNeeded: false) }
        }
    }

    // MARK: - Live State

    @Published var selectedRange: TrendRange = .sevenDays {
        didSet { recomputeTrends() }
    }

    @Published var selectedRing: RingType?
    @Published private(set) var todaySnapshot: DailyScoreSnapshot
    @Published private(set) var trendSummary: TrendSummary
    @Published private(set) var isRefreshing: Bool = false
    @Published private(set) var lastSyncedAt: Date?
    @Published private(set) var healthStatusNote: String?

    private let healthManager = HealthKitManager()
    private let defaults = UserDefaults.standard
    private var rawToday: DailyRawMetrics
    private var rawHistory: [DailyRawMetrics] = []
    private var rawConnectionState: HealthConnectionState = .missing
    private var checkinsByDay: [String: FeelingCheckin] = [:]

    private enum Keys {
        static let appearance = "steady.pref.appearance"
        static let accent = "steady.pref.accent"
        static let sleepTarget = "steady.pref.sleepTargetMin"
        static let activityStyle = "steady.pref.activityStyle"
        static let sampleMode = "steady.pref.sampleMode"
        static let checkins = "steady.data.checkins"
    }

    init() {
        let savedAppearance = AppearanceMode(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .night
        let savedAccent = AccentTheme(rawValue: defaults.string(forKey: Keys.accent) ?? "") ?? .teal
        let savedSleepTarget = defaults.object(forKey: Keys.sleepTarget) as? Int ?? 480
        let savedActivity = ActivityStyle(rawValue: defaults.string(forKey: Keys.activityStyle) ?? "") ?? .gentle
        let savedSampleMode = defaults.bool(forKey: Keys.sampleMode)

        self.appearanceMode = savedAppearance
        self.accentTheme = savedAccent
        self.sleepTargetMinutes = max(390, min(570, savedSleepTarget))
        self.activityStyle = savedActivity
        self.useSampleMode = savedSampleMode

        if let data = defaults.data(forKey: Keys.checkins),
           let decoded = try? JSONDecoder().decode([String: FeelingCheckin].self, from: data) {
            self.checkinsByDay = decoded
        }

        // Initialize with clean placeholder / sample until initial HealthKit fetch completes
        let initialSample = HealthKitManager.makeSampleData()
        self.rawToday = initialSample.today
        self.rawHistory = initialSample.history
        self.rawConnectionState = savedSampleMode ? .sample : .missing

        let todayKey = Self.dayKey(for: Date())
        let todayCheckin = self.checkinsByDay[todayKey]

        self.todaySnapshot = SteadyEngine.computeSnapshot(
            raw: initialSample.today,
            healthState: savedSampleMode ? .sample : .missing,
            sleepTargetMinutes: max(390, min(570, savedSleepTarget)),
            activityStyle: savedActivity,
            checkin: todayCheckin,
            accent: savedAccent
        )
        self.trendSummary = SteadyEngine.computeTrends(
            history: savedSampleMode ? initialSample.history : [],
            range: .sevenDays,
            sleepTargetMinutes: max(390, min(570, savedSleepTarget)),
            activityStyle: savedActivity
        )
    }

    // MARK: - Lifecycle & HealthKit Sync

    func initialLoad() async {
        await refreshHealthData(requestAuthorizationIfNeeded: true)
    }

    func connectAppleHealth() async {
        useSampleMode = false
        await refreshHealthData(requestAuthorizationIfNeeded: true)
    }

    func refreshHealthData(requestAuthorizationIfNeeded: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        if useSampleMode {
            let sample = HealthKitManager.makeSampleData()
            applySyncResult(sample)
            return
        }

        guard healthManager.isHealthDataAvailable else {
            // Gracefully fall back to sample mode on devices without HealthKit (e.g. iPad/Simulator)
            let empty = HealthKitManager.emptyDay(for: Calendar.current.startOfDay(for: Date()))
            applySyncResult(HealthSyncResult(
                connectionState: .missing,
                today: empty,
                history: [],
                statusMessage: "Apple Health is not available on this device. Enable Sample Mode in Settings to preview Steady."
            ))
            return
        }

        if requestAuthorizationIfNeeded {
            let auth = await healthManager.requestReadAuthorization()
            if !auth.authorized {
                // Likely sideloaded without HealthKit entitlements or denied
                let empty = HealthKitManager.emptyDay(for: Calendar.current.startOfDay(for: Date()))
                applySyncResult(HealthSyncResult(
                    connectionState: .missing,
                    today: empty,
                    history: [],
                    statusMessage: auth.errorMessage ?? "Apple Health access is paused. You can enable Sample Mode in Settings."
                ))
                return
            }
        }

        let result = await healthManager.fetchWellnessData(historyDays: 90)
        applySyncResult(result)
    }

    private func applySyncResult(_ result: HealthSyncResult) {
        self.rawConnectionState = result.connectionState
        self.rawToday = result.today
        self.rawHistory = result.history
        self.healthStatusNote = result.statusMessage
        self.lastSyncedAt = Date()
        recomputeAll()
    }

    // MARK: - User Interactions

    var todayCheckin: FeelingCheckin? {
        checkinsByDay[Self.dayKey(for: Date())]
    }

    func toggleCheckin(_ feeling: FeelingCheckin) {
        let key = Self.dayKey(for: Date())
        if checkinsByDay[key] == feeling {
            checkinsByDay.removeValue(forKey: key)
        } else {
            checkinsByDay[key] = feeling
        }
        if let encoded = try? JSONEncoder().encode(checkinsByDay) {
            defaults.set(encoded, forKey: Keys.checkins)
        }
        recomputeAll()
    }

    func toggleRingDetail(_ ring: RingType) {
        withAnimation(.easeInOut(duration: 0.22)) {
            if selectedRing == ring {
                selectedRing = nil
            } else {
                selectedRing = ring
            }
        }
    }

    func adjustSleepTarget(by deltaMinutes: Int) {
        sleepTargetMinutes = max(390, min(570, sleepTargetMinutes + deltaMinutes))
    }

    func breakdown(for ring: RingType) -> RingBreakdown {
        SteadyEngine.breakdown(
            for: ring,
            snapshot: todaySnapshot,
            sleepTargetMinutes: sleepTargetMinutes,
            accent: accentTheme
        )
    }

    // MARK: - CSV Export

    func makeCSVExportURL() -> URL {
        let exportHistory = rawHistory.isEmpty ? [rawToday] : rawHistory
        let csv = SteadyEngine.generateCSV(
            history: exportHistory,
            checkinsByDayKey: checkinsByDay,
            sleepTargetMinutes: sleepTargetMinutes,
            activityStyle: activityStyle
        )
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("steady-wellness-export.csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    // MARK: - Recompute & Widget Sync

    private func recomputeAll() {
        todaySnapshot = SteadyEngine.computeSnapshot(
            raw: rawToday,
            healthState: rawConnectionState,
            sleepTargetMinutes: sleepTargetMinutes,
            activityStyle: activityStyle,
            checkin: todayCheckin,
            accent: accentTheme
        )
        recomputeTrends()
        syncWidgetSnapshot()
    }

    private func recomputeTrends() {
        trendSummary = SteadyEngine.computeTrends(
            history: rawHistory,
            range: selectedRange,
            sleepTargetMinutes: sleepTargetMinutes,
            activityStyle: activityStyle
        )
    }

    func syncWidgetSnapshot() {
        // Avoid overwriting a previously synced widget snapshot with the pre-sync placeholder state
        guard lastSyncedAt != nil || todaySnapshot.healthState != .missing else { return }

        let now = Date()
        let widgetSnapshot = WidgetSnapshot(
            updatedAt: now,
            dateLabel: WidgetSnapshot.formatFullDate(now),
            shortDateLabel: WidgetSnapshot.formatShortDate(now),
            healthState: todaySnapshot.healthState,
            accentTheme: accentTheme,
            appearanceMode: appearanceMode,
            battery: todaySnapshot.battery,
            statusText: todaySnapshot.statusText,
            shortStatus: todaySnapshot.shortWidgetStatus,
            mediumStatus: todaySnapshot.mediumWidgetStatus,
            sleepPct: todaySnapshot.sleepPct,
            balancePct: todaySnapshot.balancePct,
            activityPct: todaySnapshot.activityPct,
            widgetTakeaway: todaySnapshot.widgetTakeaway
        )
        SharedSnapshotStore.save(widgetSnapshot)
        WidgetCenter.shared.reloadTimelines(ofKind: "SteadyBatteryWidget")
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Helpers

    var formattedLastSync: String {
        guard let lastSyncedAt else { return "Not synced yet" }
        if Date().timeIntervalSince(lastSyncedAt) < 45 {
            return "Last synced just now"
        }
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return "Last synced at \(formatter.string(from: lastSyncedAt))"
    }

    var appVersionFooter: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.2"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(version) (Build \(build))"
    }

    private static func dayKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: date)
    }
}
