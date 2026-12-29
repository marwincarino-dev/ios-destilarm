import AppIntents
import Foundation

/// The app installs a handler at launch. These intents always run in the app's process,
/// so the handler is never needed inside the widget extension.
@MainActor
protocol AlarmIntentHandling: AnyObject {
    func startSavedAlarm(id: UUID) async
    func endTrip() async
}

@MainActor
enum AlarmIntentBridge {
    static weak var handler: (any AlarmIntentHandling)?
}

/// Switches a saved alarm on. It opens the app because iOS only lets an app with
/// "While Using" permission start background location from the foreground.
struct StartSavedAlarmIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Saved Alarm"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @Parameter(title: "Alarm")
    var alarmID: String

    init() {}

    init(alarmID: UUID) {
        self.alarmID = alarmID.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) {
            await AlarmIntentBridge.handler?.startSavedAlarm(id: id)
        }
        return .result()
    }
}

/// Cancels the active trip, or silences it if it is ringing, without opening the app.
struct EndTripIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Turn Off Alarm"
    static let isDiscoverable = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        await AlarmIntentBridge.handler?.endTrip()
        return .result()
    }
}
