import Foundation

/// Storage shared by the app (the only writer) and the widgets (read only).
nonisolated enum AppGroup {
    static let identifier = "group.mpsc.tripalarm"

    /// Whether Pro is unlocked. The app writes it and the widgets read it.
    static let proKey = "isPro"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: identifier) ?? .standard
    }
}

nonisolated enum AppLink {
    static let scheme = "tripalarm"
    static let newAlarm = URL(string: "tripalarm://new")!
    static let trip = URL(string: "tripalarm://trip")!
    static let pro = URL(string: "tripalarm://pro")!
}

/// Stored as a type rather than as English words so Home and Office follow the app's language.
nonisolated enum PlaceKind: String, Codable, CaseIterable, Sendable, Hashable {
    case home, office, custom

    var symbolName: String {
        switch self {
        case .home: "house.fill"
        case .office: "building.2.fill"
        case .custom: "mappin.circle.fill"
        }
    }

    /// The name to show for a place. Custom names are the user's own words and are never translated.
    func title(customName: String) -> String {
        switch self {
        case .home:
            String(localized: "Home", comment: "Name of the saved alarm for where the user lives")
        case .office:
            String(localized: "Office", comment: "Name of the saved alarm for where the user works")
        case .custom:
            customName
        }
    }
}
