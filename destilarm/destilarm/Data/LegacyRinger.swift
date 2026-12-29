import AVFoundation
import AudioToolbox
import Foundation
import UserNotifications

/// Rings on iOS 18 to 25, which have no alarm API for apps.
///
/// While the app is tracking it plays a looping sound, which is heard in Silent mode.
/// Notifications back it up, but Silent mode can mute those.
@MainActor
final class LegacyRinger: NSObject, AlarmRinging, UNUserNotificationCenterDelegate {
    private enum ID {
        static let backup = "backup"
        static let ring = "ring"
        static let category = "trip-alarm"
        static let stop = "stop"
    }

    /// The backup repeats in case the first notification goes unnoticed.
    private static let repeatCount = 6
    private static let repeatInterval: TimeInterval = 30

    let events: AsyncStream<RingerEvent>

    private let continuation: AsyncStream<RingerEvent>.Continuation
    private let center = UNUserNotificationCenter.current()
    private let session = AVAudioSession.sharedInstance()
    private var player: AVAudioPlayer?
    private var vibration: Task<Void, Never>?

    override init() {
        (events, continuation) = AsyncStream.makeStream()
        super.init()
        center.delegate = self
        let stop = UNNotificationAction(identifier: ID.stop, title: String(localized: "Stop"))
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: ID.category,
                actions: [stop],
                intentIdentifiers: [],
                options: .customDismissAction
            ),
        ])
    }

    func scheduleBackup(for alarm: PlaceAlarm, at date: Date) async throws {
        // Same identifiers replace the earlier requests in place, so there is never a gap.
        for index in 0..<Self.repeatCount {
            let delay = max(1, date.timeIntervalSinceNow) + Double(index) * Self.repeatInterval
            try await center.add(request(id: "\(ID.backup)-\(index)", alarm: alarm, delay: delay))
        }
    }

    func ring(_ alarm: PlaceAlarm) async {
        startSound()
        for index in 0..<Self.repeatCount {
            let delay = 1 + Double(index) * Self.repeatInterval
            try? await center.add(request(id: "\(ID.ring)-\(index)", alarm: alarm, delay: delay))
        }
        center.removePendingNotificationRequests(withIdentifiers: identifiers(ID.backup))
    }

    func stopAll() {
        vibration?.cancel()
        vibration = nil
        if player != nil {
            player?.stop()
            player = nil
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
        let all = identifiers(ID.backup) + identifiers(ID.ring)
        center.removePendingNotificationRequests(withIdentifiers: all)
        center.removeDeliveredNotifications(withIdentifiers: all)
    }

    private func startSound() {
        guard player == nil, let url = Bundle.main.url(forResource: "Alarm", withExtension: "caf") else { return }
        do {
            // Must be mixable: iOS refuses to start a non-mixable session from the background.
            try session.setCategory(.playback, options: .duckOthers)
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = -1
            player.play()
            self.player = player
        } catch {
            player = nil // The notifications still sound.
        }
        vibration = Task {
            while !Task.isCancelled {
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    private func identifiers(_ prefix: String) -> [String] {
        (0..<Self.repeatCount).map { "\(prefix)-\($0)" }
    }

    private func request(id: String, alarm: PlaceAlarm, delay: TimeInterval) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Almost there: \(alarm.title)")
        content.body = String(localized: "Time to get ready for your stop.")
        content.sound = UNNotificationSound(named: UNNotificationSoundName("Alarm.caf"))
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = ID.category
        return UNNotificationRequest(
            identifier: id,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        )
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let isBackup = notification.request.identifier.hasPrefix("backup")
        if isBackup { await backupArrived() }
        return [.banner, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        await silence()
    }

    private func backupArrived() {
        startSound()
        continuation.yield(.backupFired)
    }

    private func silence() {
        stopAll()
        continuation.yield(.backupFired) // Closes a trip whose backup rang while suspended.
        continuation.yield(.silenced)
    }
}
