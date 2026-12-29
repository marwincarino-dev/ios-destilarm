import SwiftUI

/// Sentences shared by several screens. Kept whole so translators can reorder them.
enum AlarmText {
    static func trigger(_ trigger: AlarmTrigger, system: DistanceSystem) -> LocalizedStringResource {
        TriggerText.summary(distance: trigger.distance, leadTime: trigger.leadTime, system: system)
    }

    static func problem(_ problem: StartProblem, system: DistanceSystem) -> LocalizedStringResource {
        switch problem {
        case .locationDenied:
            "Destilarm needs your location to know when you are close. Allow it in Settings, then try again."
        case .preciseLocationOff:
            "Precise Location is off, so the alarm could ring too late. Turn it on in Settings, then try again."
        case .alarmsDenied:
            "Destilarm is not allowed to ring. Allow alarms or notifications in Settings, then try again."
        case .locationUnavailable:
            "Your location is not available yet. Move somewhere with a clearer view of the sky and try again."
        case .alreadyInRange(let distance):
            "You are already \(TripText.distance(distance, system: system)) away, so this alarm would ring at once. Choose a smaller distance or another place."
        case .alarmFailed:
            "The alarm could not be set. Try again."
        }
    }
}

extension StartProblem {
    var isFixedInSettings: Bool {
        switch self {
        case .locationDenied, .preciseLocationOff, .alarmsDenied: true
        case .locationUnavailable, .alreadyInRange, .alarmFailed: false
        }
    }
}

struct OpenSettingsButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button("Open Settings") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
    }
}
