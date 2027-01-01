import Foundation
import Observation

/// The user's defaults. Stored in the App Group so the widgets use the same units.
@MainActor
@Observable
final class AppPreferences {
    var units: UnitPreference {
        didSet { defaults.set(units.rawValue, forKey: Key.units); onUnitsChanged() }
    }
    /// `nil` follows the default of the current unit system.
    var defaultDistance: Double? {
        didSet { defaults.set(defaultDistance, forKey: Key.distance) }
    }
    var defaultLeadTime: TimeInterval {
        didSet { defaults.set(defaultLeadTime, forKey: Key.leadTime) }
    }
    var usesDistance: Bool {
        didSet { defaults.set(usesDistance, forKey: Key.usesDistance) }
    }
    var usesLeadTime: Bool {
        didSet { defaults.set(usesLeadTime, forKey: Key.usesLeadTime) }
    }
    var hasFinishedOnboarding: Bool {
        didSet { defaults.set(hasFinishedOnboarding, forKey: Key.onboarding) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let onUnitsChanged: () -> Void

    enum Key {
        static let units = "units"
        static let distance = "defaultDistance"
        static let leadTime = "defaultLeadTime"
        static let usesDistance = "usesDistance"
        static let usesLeadTime = "usesLeadTime"
        static let onboarding = "hasFinishedOnboarding"
    }

    init(defaults: UserDefaults = AppGroup.defaults, onUnitsChanged: @escaping () -> Void = {}) {
        self.defaults = defaults
        self.onUnitsChanged = onUnitsChanged
        units = defaults.string(forKey: Key.units).flatMap(UnitPreference.init) ?? .automatic
        defaultDistance = defaults.object(forKey: Key.distance) as? Double
        defaultLeadTime = defaults.object(forKey: Key.leadTime) as? Double ?? 5 * 60
        usesDistance = defaults.object(forKey: Key.usesDistance) as? Bool ?? false
        usesLeadTime = defaults.object(forKey: Key.usesLeadTime) as? Bool ?? true
        hasFinishedOnboarding = defaults.bool(forKey: Key.onboarding)
    }

    var system: DistanceSystem { .resolve(units) }

    /// The stored default, or about 500 m when none has been chosen.
    var startingDistance: Double {
        guard let defaultDistance else { return system.defaultPreset }
        return min(max(defaultDistance, TriggerLimits.storedDistance.lowerBound), TriggerLimits.storedDistance.upperBound)
    }
}
