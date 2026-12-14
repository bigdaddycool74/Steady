import Foundation
import HealthKit

/// Result of a HealthKit sync attempt.
struct HealthSyncResult {
    let connectionState: HealthConnectionState
    let today: DailyRawMetrics
    let history: [DailyRawMetrics]
    let statusMessage: String?
}

/// Read-only Apple Health reader for Sleep, Resting Heart Rate, HRV (SDNN), Steps, and Active Energy.
/// Guards all HealthKit operations with `HKHealthStore.isHealthDataAvailable()` and gracefully handles
/// missing entitlements (e.g. sideloaded builds), denied permissions, or partial/missing data.
final class HealthKitManager {
    private let healthStore: HKHealthStore?

    init() {
        if HKHealthStore.isHealthDataAvailable() {
            self.healthStore = HKHealthStore()
        } else {
            self.healthStore = nil
        }
    }

    var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable() && healthStore != nil
    }

    private var readTypes: Set<HKObjectType> {
        var types = Set<HKObjectType>()
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            types.insert(sleep)
        }
        if let rhr = HKObjectType.quantityType(forIdentifier: .restingHeartRate) {
            types.insert(rhr)
        }
        if let hrv = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) {
            types.insert(hrv)
        }
        if let steps = HKObjectType.quantityType(forIdentifier: .stepCount) {
            types.insert(steps)
        }
        if let activeEnergy = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) {
            types.insert(activeEnergy)
        }
        return types
    }

    /// Requests read-only authorization from Apple Health.
    /// Returns `true` if the authorization sheet completed without entitlement/availability error.
    func requestReadAuthorization() async -> (authorized: Bool, errorMessage: String?) {
        guard HKHealthStore.isHealthDataAvailable(), let store = healthStore else {
            return (false, "Apple Health is not available on this device.")
        }

        let typesToRead = readTypes
        guard !typesToRead.isEmpty else {
            return (false, "No HealthKit types configured.")
        }

        do {
            try await store.requestAuthorization(toShare: [], read: typesToRead)
            return (true, nil)
        } catch {
            // Sideloaded builds without HealthKit entitlement throw HKError.errorEntitlementMissing
            return (false, error.localizedDescription)
        }
    }

    /// Fetches today's metrics and up to `historyDays` of daily history from Apple Health.
    func fetchWellnessData(historyDays: Int = 90) async -> HealthSyncResult {
        let now = Date()
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)

        guard HKHealthStore.isHealthDataAvailable(), let store = healthStore else {
            let emptyToday = Self.emptyDay(for: todayStart)
            return HealthSyncResult(
                connectionState: .missing,
                today: emptyToday,
                history: [],
                statusMessage: "Apple Health is unavailable on this device."
            )
        }

        let days = max(7, min(historyDays, 180))
        guard let rangeStart = calendar.date(byAdding: .day, value: -(days - 1), to: todayStart) else {
            return HealthSyncResult(
                connectionState: .missing,
                today: Self.emptyDay(for: todayStart),
                history: [],
                statusMessage: nil
            )
        }

        async let stepsByDay = fetchDailyCumulativeSums(
            store: store,
            identifier: .stepCount,
            unit: .count(),
            startDate: rangeStart,
            endDate: now
        )
        async let energyByDay = fetchDailyCumulativeSums(
            store: store,
            identifier: .activeEnergyBurned,
            unit: .kilocalorie(),
            startDate: rangeStart,
            endDate: now
        )
        async let rhrByDay = fetchDailyDiscreteAverages(
            store: store,
            identifier: .restingHeartRate,
            unit: HKUnit.count().unitDivided(by: .minute()),
            startDate: rangeStart,
            endDate: now
        )
        async let hrvByDay = fetchDailyDiscreteAverages(
            store: store,
            identifier: .heartRateVariabilitySDNN,
            unit: .secondUnit(with: .milli),
            startDate: rangeStart,
            endDate: now
        )
        async let sleepByDay = fetchDailySleepSummaries(
            store: store,
            startDate: calendar.date(byAdding: .hour, value: -12, to: rangeStart) ?? rangeStart,
            endDate: now
        )

        let (stepsMap, energyMap, rhrMap, hrvMap, sleepMap) = await (
            stepsByDay,
            energyByDay,
            rhrByDay,
            hrvByDay,
            sleepByDay
        )

        // Compute personal rolling baselines from available history
        let allRHR = Array(rhrMap.values)
        let baselineRHR: Double? = allRHR.isEmpty ? nil : (allRHR.reduce(0, +) / Double(allRHR.count))

        let allHRV = Array(hrvMap.values)
        let baselineHRV: Double? = allHRV.isEmpty ? nil : (allHRV.reduce(0, +) / Double(allHRV.count))

        var history: [DailyRawMetrics] = []
        history.reserveCapacity(days)

        for offset in stride(from: days - 1, through: 0, by: -1) {
            guard let dayDate = calendar.date(byAdding: .day, value: -offset, to: todayStart) else { continue }
            let sleepTuple = sleepMap[dayDate]
            let stepsVal = stepsMap[dayDate].map { Int($0.rounded()) }
            let energyVal = energyMap[dayDate]
            let activeMinutes: Int? = {
                if let kcal = energyVal, kcal > 0 {
                    return max(1, Int((kcal / 7.5).rounded()))
                }
                if let steps = stepsVal, steps > 0 {
                    return max(1, Int((Double(steps) / 140.0).rounded()))
                }
                return nil
            }()

            let metrics = DailyRawMetrics(
                date: dayDate,
                sleepMinutes: sleepTuple?.totalMinutes,
                deepAndRemMinutes: sleepTuple?.restorativeMinutes,
                restingHeartRate: rhrMap[dayDate],
                baselineRestingHeartRate: baselineRHR,
                hrvSDNN: hrvMap[dayDate],
                baselineHRV: baselineHRV,
                steps: stepsVal,
                activeEnergyKcal: energyVal,
                estimatedActiveMinutes: activeMinutes
            )
            history.append(metrics)
        }

        let todayMetrics = history.last ?? Self.emptyDay(for: todayStart)

        let connectionState: HealthConnectionState
        if !todayMetrics.hasAnyData {
            let hasHistoricalData = history.contains { $0.hasAnyData }
            connectionState = hasHistoricalData ? .partial : .missing
        } else if todayMetrics.hasSleep && todayMetrics.hasBalance && todayMetrics.hasActivity {
            connectionState = .connected
        } else {
            connectionState = .partial
        }

        return HealthSyncResult(
            connectionState: connectionState,
            today: todayMetrics,
            history: history,
            statusMessage: nil
        )
    }

    // MARK: - HealthKit Queries

    private func fetchDailyCumulativeSums(
        store: HKHealthStore,
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        startDate: Date,
        endDate: Date
    ) async -> [Date: Double] {
        guard let quantityType = HKObjectType.quantityType(forIdentifier: identifier) else { return [:] }
        let calendar = Calendar.current
        let anchorDate = calendar.startOfDay(for: startDate)
        let interval = DateComponents(day: 1)
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: quantityType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: anchorDate,
                intervalComponents: interval
            )
            query.initialResultsHandler = { _, results, _ in
                var map: [Date: Double] = [:]
                results?.enumerateStatistics(from: startDate, to: endDate) { stats, _ in
                    if let sum = stats.sumQuantity() {
                        let value = sum.doubleValue(for: unit)
                        if value > 0 {
                            map[calendar.startOfDay(for: stats.startDate)] = value
                        }
                    }
                }
                continuation.resume(returning: map)
            }
            store.execute(query)
        }
    }

    private func fetchDailyDiscreteAverages(
        store: HKHealthStore,
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        startDate: Date,
        endDate: Date
    ) async -> [Date: Double] {
        guard let quantityType = HKObjectType.quantityType(forIdentifier: identifier) else { return [:] }
        let calendar = Calendar.current
        let anchorDate = calendar.startOfDay(for: startDate)
        let interval = DateComponents(day: 1)
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: quantityType,
                quantitySamplePredicate: predicate,
                options: .discreteAverage,
                anchorDate: anchorDate,
                intervalComponents: interval
            )
            query.initialResultsHandler = { _, results, _ in
                var map: [Date: Double] = [:]
                results?.enumerateStatistics(from: startDate, to: endDate) { stats, _ in
                    if let avg = stats.averageQuantity() {
                        let value = avg.doubleValue(for: unit)
                        if value > 0 {
                            map[calendar.startOfDay(for: stats.startDate)] = value
                        }
                    }
                }
                continuation.resume(returning: map)
            }
            store.execute(query)
        }
    }

    private struct SleepDaySummary {
        var totalMinutes: Double
        var restorativeMinutes: Double
    }

    private func fetchDailySleepSummaries(
        store: HKHealthStore,
        startDate: Date,
        endDate: Date
    ) async -> [Date: SleepDaySummary] {
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [:] }
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [sort]
            ) { _, samples, _ in
                guard let categorySamples = samples as? [HKCategorySample] else {
                    continuation.resume(returning: [:])
                    return
                }

                let calendar = Calendar.current
                // Group sleep intervals by wake-up day (endDate's calendar day)
                var asleepIntervalsByDay: [Date: [(Date, Date)]] = [:]
                var restorativeMinutesByDay: [Date: Double] = [:]

                for sample in categorySamples {
                    let value = sample.value
                    let isAsleep: Bool
                    let isRestorative: Bool

                    if #available(iOS 16.0, *) {
                        isAsleep = value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
                            || value == HKCategoryValueSleepAnalysis.asleepCore.rawValue
                            || value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue
                            || value == HKCategoryValueSleepAnalysis.asleepREM.rawValue
                        isRestorative = value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue
                            || value == HKCategoryValueSleepAnalysis.asleepREM.rawValue
                    } else {
                        isAsleep = value == HKCategoryValueSleepAnalysis.asleep.rawValue
                        isRestorative = false
                    }

                    guard isAsleep else { continue }
                    let dayKey = calendar.startOfDay(for: sample.endDate)
                    asleepIntervalsByDay[dayKey, default: []].append((sample.startDate, sample.endDate))

                    if isRestorative {
                        let mins = sample.endDate.timeIntervalSince(sample.startDate) / 60.0
                        if mins > 0 {
                            restorativeMinutesByDay[dayKey, default: 0] += mins
                        }
                    }
                }

                var result: [Date: SleepDaySummary] = [:]
                for (day, intervals) in asleepIntervalsByDay {
                    let mergedMinutes = Self.mergedIntervalMinutes(intervals)
                    if mergedMinutes > 0 {
                        let restorative = restorativeMinutesByDay[day] ?? (mergedMinutes * 0.43)
                        result[day] = SleepDaySummary(
                            totalMinutes: mergedMinutes,
                            restorativeMinutes: min(mergedMinutes, restorative)
                        )
                    }
                }
                continuation.resume(returning: result)
            }
            store.execute(query)
        }
    }

    /// Merges overlapping sleep intervals so multiple Apple Watch / iPhone sources are never double-counted.
    private static func mergedIntervalMinutes(_ intervals: [(Date, Date)]) -> Double {
        let sorted = intervals
            .filter { $0.1 > $0.0 }
            .sorted { $0.0 < $1.0 }
        guard let first = sorted.first else { return 0 }

        var merged: [(Date, Date)] = [first]
        for current in sorted.dropFirst() {
            let lastIndex = merged.count - 1
            if current.0 <= merged[lastIndex].1 {
                merged[lastIndex].1 = max(merged[lastIndex].1, current.1)
            } else {
                merged.append(current)
            }
        }

        return merged.reduce(0.0) { $0 + $1.1.timeIntervalSince($1.0) / 60.0 }
    }

    static func emptyDay(for date: Date) -> DailyRawMetrics {
        DailyRawMetrics(
            date: date,
            sleepMinutes: nil,
            deepAndRemMinutes: nil,
            restingHeartRate: nil,
            baselineRestingHeartRate: nil,
            hrvSDNN: nil,
            baselineHRV: nil,
            steps: nil,
            activeEnergyKcal: nil,
            estimatedActiveMinutes: nil
        )
    }

    // MARK: - Sample Fallback Data (for Sideloaded Builds / Simulator Preview)

    /// Generates realistic, deterministic sample metrics matching `steady_simulator.html`
    /// so users sideloading without HealthKit entitlements can still experience Steady cleanly.
    static func makeSampleData(referenceDate: Date = Date()) -> HealthSyncResult {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: referenceDate)

        // 90 days of realistic daily wellness history ending with today matching the simulator's exact baseline:
        // Today: 7h 40m sleep (460m), 3h 18m Deep+REM (198m), 54 bpm RHR (baseline 56), 62 ms HRV (baseline 58), 5,420 steps, 28 active min
        let last7Sleep: [Double] = [445, 465, 470, 415, 455, 468, 460]
        let last7RHR: [Double] = [56, 55, 54, 58, 56, 55, 54]
        let last7HRV: [Double] = [56, 59, 63, 49, 57, 60, 62]
        let last7Steps: [Int] = [4800, 5600, 6300, 8900, 4400, 5200, 5420]
        let last7Energy: [Double] = [270, 315, 355, 495, 245, 290, 325]
        let last7ActiveMin: [Int] = [24, 29, 34, 52, 21, 26, 28]

        var history: [DailyRawMetrics] = []
        let totalDays = 90

        for offset in stride(from: totalDays - 1, through: 0, by: -1) {
            guard let dayDate = calendar.date(byAdding: .day, value: -offset, to: todayStart) else { continue }
            if offset < 7 {
                let idx = 6 - offset
                let sleep = last7Sleep[idx]
                history.append(
                    DailyRawMetrics(
                        date: dayDate,
                        sleepMinutes: sleep,
                        deepAndRemMinutes: idx == 6 ? 198 : (sleep * 0.42).rounded(),
                        restingHeartRate: last7RHR[idx],
                        baselineRestingHeartRate: 56,
                        hrvSDNN: last7HRV[idx],
                        baselineHRV: 58,
                        steps: last7Steps[idx],
                        activeEnergyKcal: last7Energy[idx],
                        estimatedActiveMinutes: last7ActiveMin[idx]
                    )
                )
            } else {
                // Smooth deterministic historical variation for 30D / 90D / All trends
                let wave = sin(Double(offset) * 0.45)
                let wave2 = cos(Double(offset) * 0.28)
                let sleep = max(385, min(510, 450 + wave * 28 + wave2 * 14))
                let rhr = max(52, min(61, 56.5 - wave * 1.8))
                let hrv = max(46, min(69, 57.5 + wave * 5.5 + wave2 * 2.5))
                let steps = Int(max(3200, min(9400, 5500 + wave2 * 1550 + wave * 700)))
                let energy = max(190, min(520, 315 + wave2 * 85 + wave * 40))
                let activeMin = Int((energy / 11.2).rounded())

                history.append(
                    DailyRawMetrics(
                        date: dayDate,
                        sleepMinutes: sleep.rounded(),
                        deepAndRemMinutes: (sleep * 0.42).rounded(),
                        restingHeartRate: (rhr * 10).rounded() / 10,
                        baselineRestingHeartRate: 56,
                        hrvSDNN: hrv.rounded(),
                        baselineHRV: 58,
                        steps: steps,
                        activeEnergyKcal: energy.rounded(),
                        estimatedActiveMinutes: activeMin
                    )
                )
            }
        }

        let today = history.last ?? Self.emptyDay(for: todayStart)
        return HealthSyncResult(
            connectionState: .sample,
            today: today,
            history: history,
            statusMessage: "Showing sample wellness data"
        )
    }
}
