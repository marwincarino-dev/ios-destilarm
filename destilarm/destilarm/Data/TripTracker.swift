import CoreLocation
import Foundation

/// Follows the user during a trip, including while the phone is locked.
///
/// `CLLocationManager` is used rather than `CLLocationUpdate.liveUpdates` because live updates
/// let iOS suspend the app when it is stationary, which would silence it at a station.
@MainActor
final class TripTracker: NSObject, LocationTracking, CLLocationManagerDelegate {
    let samples: AsyncStream<LocationSample>

    private let continuation: AsyncStream<LocationSample>.Continuation
    private let manager = CLLocationManager()
    private let oneShot = CLLocationManager()
    private var session: CLBackgroundActivitySession?
    private var waiters: [CheckedContinuation<CLLocation?, Never>] = []
    private var timeout: Task<Void, Never>?

    override init() {
        (samples, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
        super.init()
        manager.delegate = self
        manager.activityType = .otherNavigation
        manager.pausesLocationUpdatesAutomatically = false
        manager.distanceFilter = kCLDistanceFilterNone
        oneShot.delegate = self
        oneShot.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    func start() {
        session?.invalidate()
        session = CLBackgroundActivitySession()
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        session?.invalidate()
        session = nil
    }

    func setPrecision(_ precision: TrackingPrecision) {
        let accuracy = switch precision {
        case .relaxed: kCLLocationAccuracyHundredMeters
        case .precise: kCLLocationAccuracyBest
        }
        if manager.desiredAccuracy != accuracy { manager.desiredAccuracy = accuracy }
    }

    func currentLocation() async -> LocationSample? {
        if let recent = oneShot.location, abs(recent.timestamp.timeIntervalSinceNow) < 15,
           recent.horizontalAccuracy >= 0, recent.horizontalAccuracy <= 200 {
            return Self.sample(recent)
        }
        let fresh = await withCheckedContinuation { waiter in
            waiters.append(waiter)
            guard waiters.count == 1 else { return }
            oneShot.startUpdatingLocation()
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled else { return }
                self?.finishOneShot(nil)
            }
        }
        if let fresh { return Self.sample(fresh) }
        // Underground there may be no new fix. A position from the last few minutes is still useful.
        guard let last = oneShot.location, abs(last.timestamp.timeIntervalSinceNow) < 600 else { return nil }
        return Self.sample(last)
    }

    private func finishOneShot(_ location: CLLocation?) {
        timeout?.cancel()
        timeout = nil
        oneShot.stopUpdatingLocation()
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume(returning: location) }
    }

    private static func sample(_ location: CLLocation) -> LocationSample {
        LocationSample(
            coordinate: Coordinate(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            ),
            accuracy: location.horizontalAccuracy,
            timestamp: location.timestamp
        )
    }

    // MARK: CLLocationManagerDelegate

    func locationManager(_ source: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        if source === oneShot {
            let isUsable = latest.horizontalAccuracy >= 0 && latest.horizontalAccuracy <= 200
                && abs(latest.timestamp.timeIntervalSinceNow) < 15
            if isUsable { finishOneShot(latest) }
        } else {
            continuation.yield(Self.sample(latest))
        }
    }

    func locationManager(_ source: CLLocationManager, didFailWithError error: any Error) {
        // `.locationUnknown` is temporary and iOS keeps trying. The backup alarm covers the rest.
        if source === oneShot, (error as? CLError)?.code == .denied { finishOneShot(nil) }
    }
}
