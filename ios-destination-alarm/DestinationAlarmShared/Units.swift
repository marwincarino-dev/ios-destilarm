import Foundation

nonisolated enum UnitPreference: String, Codable, CaseIterable, Sendable {
    case automatic, metric, us, uk
}

nonisolated enum DistanceSystem: String, Codable, Sendable, Hashable {
    case metric, us, uk

    static func resolve(_ preference: UnitPreference, locale: Locale = .current) -> DistanceSystem {
        switch preference {
        case .metric: return .metric
        case .us: return .us
        case .uk: return .uk
        case .automatic:
            switch locale.measurementSystem {
            case .us: return .us
            case .uk: return .uk
            default: return .metric
            }
        }
    }

    /// Distances the default is based on, in metres. The second is about 500 m.
    var presets: [Double] {
        switch self {
        case .metric: [200, 500, 1_000, 2_000, 3_000, 5_000]
        case .us: [0.1, 0.3, 0.5, 1, 2, 3].map { $0 * Self.metersPerMile }
        case .uk: [200 * Self.metersPerYard, 500 * Self.metersPerYard] + [0.5, 1, 2, 3].map { $0 * Self.metersPerMile }
        }
    }

    /// About 500 m in every system.
    var defaultPreset: Double { presets[1] }

    static let metersPerMile = 1_609.344
    static let metersPerYard = 0.9144
    static let metersPerFoot = 0.3048

    /// Round distances offered after Custom, from about 100 m to 1 km.
    var choiceDistances: [Double] {
        switch self {
        case .metric:
            stride(from: 100.0, through: 1_000.0, by: 100.0).map { $0 }
        case .us:
            ([300, 600, 900].map { $0 * Self.metersPerFoot }
                + [0.25, 0.5].map { $0 * Self.metersPerMile }).sorted()
        case .uk:
            ([200, 400, 600, 800, 1_000].map { $0 * Self.metersPerYard }
                + [0.5].map { $0 * Self.metersPerMile }).sorted()
        }
    }
}

/// Limits for the alarm sheet and Settings.
nonisolated enum TriggerLimits {
    /// City trips are often 500 m to 2 km. A fast train needs about 3 km for a short warning.
    static let sliderDistance = 0.0...3_000.0
    static let sliderStep = 50.0
    /// A saved distance from before this range is kept, up to 100 km.
    static let storedDistance = 0.0...100_000.0
    /// 5 min covers a short hop. After that, 10 min steps up to 1 hr are enough for a commute.
    static let menuLeadTime: [TimeInterval] = [5, 10, 20, 30, 40, 50, 60].map { Double($0) * 60 }
}

nonisolated enum TripText {
    /// A short distance such as "500 m", "1.2 km", "0.3 mi" or "500 yd".
    static func distance(_ meters: Double, system: DistanceSystem, locale: Locale = .current) -> String {
        let value = max(0, meters)
        let measurement: Measurement<UnitLength>
        let fraction: Int

        switch system {
        case .metric:
            let rounded = (value / 10).rounded() * 10
            if rounded < 1_000 {
                measurement = .init(value: rounded, unit: .meters)
                fraction = 0
            } else {
                measurement = .init(value: value / 1_000, unit: .kilometers)
                fraction = value < 20_000 ? 1 : 0
            }
        case .us:
            let feet = (value / DistanceSystem.metersPerFoot / 50).rounded() * 50
            if feet < 1_000 {
                measurement = .init(value: feet, unit: .feet)
                fraction = 0
            } else {
                measurement = .init(value: value / DistanceSystem.metersPerMile, unit: .miles)
                fraction = value < 32_000 ? 1 : 0
            }
        case .uk:
            let yards = (value / DistanceSystem.metersPerYard / 10).rounded() * 10
            if yards < 800 {
                measurement = .init(value: yards, unit: .yards)
                fraction = 0
            } else {
                measurement = .init(value: value / DistanceSystem.metersPerMile, unit: .miles)
                fraction = value < 32_000 ? 1 : 0
            }
        }

        return measurement.formatted(
            .measurement(
                width: .abbreviated,
                usage: .asProvided,
                numberFormatStyle: .number.precision(.fractionLength(0...fraction))
            )
            .locale(locale)
        )
    }

    /// A short duration such as "5 min" or "1 hr, 10 min", never less than one minute.
    static func duration(_ seconds: TimeInterval, locale: Locale = .current) -> String {
        let minutes = max(1, Int((seconds / 60).rounded()))
        return Duration.seconds(minutes * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale)
        )
    }
}
