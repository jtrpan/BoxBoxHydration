import Foundation
import HealthKit
import BoxBoxKit

/// HealthKit edge. Everything degrades gracefully: no Health, denied permissions, or a free
/// team without the entitlement just mean "no workouts, no water export".
@MainActor
final class HealthService {
    let store = HKHealthStore()
    private let water = HKQuantityType(.dietaryWater)
    private var reconciling = false
    private var reconcileAgain = false
    private var observing = false

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }
    var canWriteWater: Bool { isAvailable && store.authorizationStatus(for: water) == .sharingAuthorized }

    private var readTypes: Set<HKObjectType> {
        [HKObjectType.workoutType(), HKQuantityType(.bodyMass), HKQuantityType(.height),
         HKQuantityType(.activeEnergyBurned), water]
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: [water], read: readTypes)
            startObservingWorkouts()
            await refreshTodaysWorkouts()
            await reconcile()
            return true
        } catch {
            return false
        }
    }

    // MARK: Water export

    /// Bring Health in line with the ledger: write new/edited laps, delete undone ones.
    /// Each sample carries the lap's UUID as `HKMetadataKeySyncIdentifier`, so a re-save replaces
    /// instead of duplicating, and a delete finds exactly the right sample.
    func reconcile() async {
        guard canWriteWater else { return }
        if reconciling { reconcileAgain = true; return }
        reconciling = true
        defer { reconciling = false }
        repeat {
            reconcileAgain = false
            let ledger = PitWall.store.read()
            let cutoff = Clock.now.addingTimeInterval(-30 * 86400)
            for d in ledger.drinks where d.date >= cutoff || ledger.healthWritten[d.id.uuidString] != nil {
                let key = d.id.uuidString
                let version = Self.version(d)
                if d.deleted {
                    guard ledger.healthWritten[key] != nil else { continue }
                    let predicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [key])
                    if (try? await store.deleteObjects(of: water, predicate: predicate)) != nil {
                        PitWall.store.update { $0.healthWritten[key] = nil }
                    }
                } else if ledger.healthWritten[key] != version {
                    let sample = HKQuantitySample(
                        type: water, quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: Double(d.ml)),
                        start: d.date, end: d.date,
                        metadata: [HKMetadataKeySyncIdentifier: key, HKMetadataKeySyncVersion: version,
                                   HKMetadataKeyTimeZone: d.timeZoneID])
                    if (try? await store.save(sample)) != nil {
                        PitWall.store.update { $0.healthWritten[key] = version }
                    }
                }
            }
        } while reconcileAgain
    }

    static func version(_ d: Drink) -> Int { Int(d.modified.timeIntervalSince1970 * 1000) }

    // MARK: Body

    func latest(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        guard isAvailable else { return nil }
        let q = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(id))],
                                        sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        return try? await q.result(for: store).first?.quantity.doubleValue(for: unit)
    }

    // MARK: Workouts ("wet races")

    /// Pull today's workouts into the ledger. Returns workouts that are new to the ledger.
    @discardableResult
    func refreshTodaysWorkouts() async -> [Workout] {
        guard isAvailable else { return [] }
        let ledger = PitWall.store.read()
        let day = ledger.settings.clock.dayKey(for: Clock.now, in: .current)
        let bounds = ledger.settings.clock.bounds(of: day, in: .current)
        let q = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: bounds.lowerBound, end: bounds.upperBound))],
            sortDescriptors: [SortDescriptor(\.endDate)])
        guard let found = try? await q.result(for: store) else { return [] }
        let mapped = found.map { w in
            Workout(id: w.uuid, kind: Self.kind(w.workoutActivityType), start: w.startDate, end: w.endDate,
                    activeKcal: w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()),
                    distanceM: w.totalDistance?.doubleValue(for: .meter()))
        }
        let known = Set(ledger.workouts.map(\.id))
        let new = mapped.filter { !known.contains($0.id) }
        if !new.isEmpty {
            let before = Race.snapshot(ledger, now: Clock.now).targetMl
            let after = PitWall.mutate(.edited) { $0.workouts += new }
            let added = Race.snapshot(after, now: Clock.now).targetMl - before
            // Nudge for workouts that just finished (not ones discovered hours later).
            let fresh = new.filter { Clock.now.timeIntervalSince($0.end) < 2 * 3600 && !after.nudgedWorkouts.contains($0.id) }
            if added > 0, !fresh.isEmpty, after.settings.remindersOn {
                Notifications.scheduleWetRace(addedMl: added, ledger: after, after: 5 * 60)
                PitWall.store.update { $0.nudgedWorkouts += fresh.map(\.id) }
            }
        }
        return new
    }

    /// Background delivery: HealthKit wakes the app when a workout is saved (e.g. synced from the
    /// watch after a swim). Requires the background-delivery entitlement; limits in the README.
    func startObservingWorkouts() {
        guard isAvailable, !observing else { return }
        observing = true
        let type = HKObjectType.workoutType()
        let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
            guard error == nil else { completion(); return }
            Task { @MainActor in
                await AppServices.shared.health.refreshTodaysWorkouts()
                completion()
            }
        }
        store.execute(query)
        store.enableBackgroundDelivery(for: type, frequency: .immediate) { _, _ in }
    }

    static func kind(_ t: HKWorkoutActivityType) -> Workout.Kind {
        switch t {
        case .swimming, .waterPolo, .waterFitness: .swim
        case .running, .trackAndField: .run
        case .cycling, .handCycling: .cycle
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining, .crossTraining: .strength
        case .highIntensityIntervalTraining, .mixedCardio, .rowing, .boxing, .kickboxing, .martialArts: .hiit
        case .walking, .hiking: .walk
        default: .other
        }
    }
}
