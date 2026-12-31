import ActivityKit
import AlarmKit
import AppIntents
import Foundation
import SwiftUI

/// Rings with the system alarm on iOS 26 and later, which sounds through Silent mode and Focus.
@available(iOS 26.0, *)
@MainActor
final class AlarmKitRinger: AlarmRinging {
    nonisolated struct Metadata: AlarmMetadata {}

    let events: AsyncStream<RingerEvent>

    private let continuation: AsyncStream<RingerEvent>.Continuation
    private let manager = AlarmManager.shared
    /// Used if the system refuses to schedule an alarm at the moment it must ring.
    private let fallback: any AlarmRinging
    private var alertingIDs: Set<UUID> = []
    private var observers: [Task<Void, Never>] = []

    init(fallback: any AlarmRinging) {
        self.fallback = fallback
        (events, continuation) = AsyncStream.makeStream()
        observers = [
            Task { [weak self] in
                for await alarms in AlarmManager.shared.alarmUpdates { self?.update(alarms) }
            },
            Task { [continuation, events = fallback.events] in
                for await event in events { continuation.yield(event) }
            },
        ]
    }

    func scheduleBackup(for alarm: PlaceAlarm, at date: Date) async throws {
        let id = UUID()
        try await schedule(alarm, id: id, at: date)
        cancelScheduled(except: id)
    }

    func ring(_ alarm: PlaceAlarm) async {
        // The backup may have started ringing a moment ago. One alarm is enough.
        guard alertingIDs.isEmpty else {
            cancelScheduled(except: nil)
            return
        }
        let id = UUID()
        do {
            try await schedule(alarm, id: id, at: .now.addingTimeInterval(1))
            cancelScheduled(except: id)
        } catch {
            await fallback.ring(alarm)
        }
    }

    func stopAll() {
        for alarm in (try? manager.alarms) ?? [] {
            if alarm.state == .alerting {
                try? manager.stop(id: alarm.id)
            } else {
                try? manager.cancel(id: alarm.id)
            }
        }
        alertingIDs = []
        fallback.stopAll()
    }

    private func schedule(_ alarm: PlaceAlarm, id: UUID, at date: Date) async throws {
        let title: LocalizedStringResource = "Almost there: \(alarm.title)"
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title)
        } else {
            alert = AlarmPresentation.Alert(
                title: title,
                stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill")
            )
        }
        let attributes = AlarmAttributes<Metadata>(
            presentation: AlarmPresentation(alert: alert),
            tintColor: .orange
        )
        _ = try await AlarmManager.shared.schedule(
            id: id,
            configuration: .alarm(schedule: .fixed(date), attributes: attributes, stopIntent: EndTripIntent())
        )
    }

    private func cancelScheduled(except kept: UUID?) {
        for alarm in (try? manager.alarms) ?? [] where alarm.id != kept && alarm.state != .alerting {
            try? manager.cancel(id: alarm.id)
        }
    }

    private func update(_ alarms: [Alarm]) {
        let alerting = Set(alarms.filter { $0.state == .alerting }.map(\.id))
        let previous = alertingIDs
        alertingIDs = alerting
        if previous.isEmpty, !alerting.isEmpty {
            continuation.yield(.backupFired)
        } else if !previous.isEmpty, alerting.isEmpty {
            continuation.yield(.silenced)
        }
    }
}
