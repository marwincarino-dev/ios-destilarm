import AlarmKit
import CoreLocation
import Foundation
import UserNotifications

@MainActor
final class Permissions: NSObject, PermissionProviding, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiters: [CheckedContinuation<Void, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
    }

    func requestForTrip() async -> StartProblem? {
        guard await requestLocation() else { return .locationDenied }

        if manager.accuracyAuthorization == .reducedAccuracy {
            try? await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "TripAlarm")
            guard manager.accuracyAuthorization == .fullAccuracy else { return .preciseLocationOff }
        }
        return await requestAlarms() ? nil : .alarmsDenied
    }

    func requestLocation() async -> Bool {
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { waiter in
                waiters.append(waiter)
                manager.requestWhenInUseAuthorization()
            }
        }
        return isLocationAllowed
    }

    func status() async -> PermissionStatus {
        let location: PermissionStatus.State = switch manager.authorizationStatus {
        case .notDetermined: .notAsked
        case .authorizedAlways, .authorizedWhenInUse: .allowed
        default: .denied
        }
        return PermissionStatus(
            location: location,
            isPrecise: manager.accuracyAuthorization == .fullAccuracy,
            alarms: await alarmState()
        )
    }

    private var isLocationAllowed: Bool {
        [.authorizedAlways, .authorizedWhenInUse].contains(manager.authorizationStatus)
    }

    private func requestAlarms() async -> Bool {
        if #available(iOS 26.0, *) {
            return (try? await AlarmManager.shared.requestAuthorization()) == .authorized
        }
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    private func alarmState() async -> PermissionStatus.State {
        if #available(iOS 26.0, *) {
            return switch AlarmManager.shared.authorizationState {
            case .authorized: .allowed
            case .denied: .denied
            default: .notAsked
            }
        }
        return switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    func locationManagerDidChangeAuthorization(_ source: CLLocationManager) {
        guard source.authorizationStatus != .notDetermined else { return }
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume() }
    }
}
