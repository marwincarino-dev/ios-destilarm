import CoreLocation
import Foundation
import MapKit

@MainActor
final class MapKitPlaceSearch: NSObject, PlaceSearching, MKLocalSearchCompleterDelegate {
    private let completer = MKLocalSearchCompleter()
    private let geocoder = CLGeocoder()
    private let locationManager = CLLocationManager()
    private var completions: [String: MKLocalSearchCompletion] = [:]
    private var waiter: CheckedContinuation<[PlaceSuggestion], Never>?

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func suggestions(for query: String) async -> [PlaceSuggestion] {
        finish(with: [])
        if let here = currentCoordinate() {
            completer.region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: here.latitude, longitude: here.longitude),
                latitudinalMeters: 60_000,
                longitudinalMeters: 60_000
            )
        }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                waiter = continuation
                if completer.queryFragment == query {
                    finish(with: mapped(completer.results))
                } else {
                    completer.queryFragment = query
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.cancelSearch(for: query) }
        }
    }

    func place(for suggestion: PlaceSuggestion) async -> Place? {
        guard let completion = completions[suggestion.id] else { return nil }
        let response = try? await MKLocalSearch(request: .init(completion: completion)).start()
        guard let item = response?.mapItems.first else { return nil }
        let coordinate = item.placemark.coordinate
        return Place(
            name: item.name ?? suggestion.title,
            detail: suggestion.subtitle,
            coordinate: Coordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
        )
    }

    func place(at coordinate: Coordinate) async -> Place {
        geocoder.cancelGeocode()
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let placemark = try? await geocoder.reverseGeocodeLocation(location).first
        return Place(
            name: placemark?.name ?? String(localized: "Chosen place", comment: "Name for a map location that has no address"),
            detail: placemark?.locality ?? "",
            coordinate: coordinate
        )
    }

    func currentCoordinate() -> Coordinate? {
        locationManager.location.map {
            Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
        }
    }

    private func cancelSearch(for query: String) {
        if completer.queryFragment == query { finish(with: []) }
    }

    private func finish(with results: [PlaceSuggestion]) {
        waiter?.resume(returning: results)
        waiter = nil
    }

    private func mapped(_ results: [MKLocalSearchCompletion]) -> [PlaceSuggestion] {
        completions = [:]
        var suggestions: [PlaceSuggestion] = []
        // Results without a subtitle are searches such as "coffee", not places.
        for result in results where !result.subtitle.isEmpty {
            let id = "\(result.title)|\(result.subtitle)"
            guard completions[id] == nil else { continue }
            completions[id] = result
            suggestions.append(PlaceSuggestion(id: id, title: result.title, subtitle: result.subtitle))
        }
        return suggestions
    }

    // MARK: MKLocalSearchCompleterDelegate

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        finish(with: mapped(completer.results))
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {
        finish(with: [])
    }
}

@MainActor
struct MapKitTravelTime: TravelTimeProviding {
    func travelTime(from start: Coordinate, to end: Coordinate) async -> TimeInterval? {
        for transport in [MKDirectionsTransportType.transit, .automobile] {
            let request = MKDirections.Request()
            request.source = Self.item(start)
            request.destination = Self.item(end)
            request.transportType = transport
            if let eta = try? await MKDirections(request: request).calculateETA() {
                return eta.expectedTravelTime
            }
        }
        return nil
    }

    private static func item(_ coordinate: Coordinate) -> MKMapItem {
        MKMapItem(placemark: MKPlacemark(
            coordinate: CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude)
        ))
    }
}
