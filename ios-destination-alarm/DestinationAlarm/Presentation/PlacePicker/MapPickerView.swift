import MapKit
import SwiftUI

@MainActor
@Observable
final class MapPickerViewModel {
    private(set) var place: Place?
    private(set) var userCoordinate: Coordinate?
    private(set) var isFindingLocation = false
    private var lookup: Task<Void, Never>?
    private var lastLookup: Coordinate?

    private let places: any PlaceSearching
    private let tracker: any LocationTracking
    private let permissions: any PermissionProviding
    private let original: Place?

    /// `original` is the place whose pin is being moved, if there is one.
    init(
        places: any PlaceSearching,
        tracker: any LocationTracking,
        permissions: any PermissionProviding,
        original: Place? = nil
    ) {
        self.places = places
        self.tracker = tracker
        self.permissions = permissions
        self.original = original
    }

    func findUser() async {
        guard !isFindingLocation else { return }
        isFindingLocation = true
        defer { isFindingLocation = false }
        guard await permissions.requestLocation() else {
            userCoordinate = nil
            return
        }
        if let cached = places.currentCoordinate() { userCoordinate = cached }
        if let sample = await tracker.currentLocation() {
            userCoordinate = sample.coordinate
        }
    }

    func moved(to coordinate: Coordinate) {
        // A layout change can nudge the map by a metre or two. That is not a new place.
        if let lastLookup, lastLookup.distance(to: coordinate) < 8, place != nil || lookup != nil { return }
        lookup?.cancel()
        if let corrected = original?.corrected(to: coordinate) {
            place = corrected
            lastLookup = coordinate
            return
        }
        place = nil
        lastLookup = coordinate
        lookup = Task {
            // Apple limits address lookups, so wait until the map settles.
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let found = await places.place(at: coordinate)
            guard !Task.isCancelled else { return }
            place = found
        }
    }
}

struct MapPickerView: View {
    @State private var viewModel: MapPickerViewModel
    @State private var camera: MapCameraPosition
    @State private var hasCenteredOnUser = false
    @State private var userMovedMap = false
    @State private var cameraEvents = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let isMovingPin: Bool
    private let onPicked: (Place) -> Void

    /// Starts at `original` to move its pin, or at the user's location to pick a new place.
    init(
        places: any PlaceSearching,
        tracker: any LocationTracking,
        permissions: any PermissionProviding,
        original: Place? = nil,
        onPicked: @escaping (Place) -> Void
    ) {
        _viewModel = State(wrappedValue: MapPickerViewModel(
            places: places, tracker: tracker, permissions: permissions, original: original
        ))
        let start = original.map { place in
            Self.region(around: place.coordinate, meters: 600)
        } ?? places.currentCoordinate().map { Self.region(around: $0, meters: Self.streetZoom) }
        _camera = State(initialValue: start ?? .automatic)
        isMovingPin = original != nil
        self.onPicked = onPicked
    }

    var body: some View {
        Map(position: $camera) {
            if let here = viewModel.userCoordinate {
                Annotation("Your location", coordinate: CLLocationCoordinate2D(
                    latitude: here.latitude, longitude: here.longitude
                )) {
                    LocationDot()
                }
                .annotationTitles(.hidden)
            }
        }
        .mapControls {
            MapCompass()
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            cameraEvents += 1
            // The first event is the map appearing. A later one is the user dragging.
            if cameraEvents > 1 { userMovedMap = true }
            let center = context.region.center
            viewModel.moved(to: Coordinate(latitude: center.latitude, longitude: center.longitude))
        }
        .overlay {
            Image(systemName: "mappin")
                .font(.system(size: 40))
                .foregroundStyle(.red)
                .shadow(radius: 2)
                // The tip of the pin, not its middle, marks the centre.
                .alignmentGuide(VerticalAlignment.center) { $0[.bottom] }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .topTrailing) { recenterButton }
        .safeAreaInset(edge: .bottom) { confirmation }
        .navigationTitle(isMovingPin ? "Move Pin" : "Choose on map")
        .navigationBarTitleDisplayMode(.inline)
        .task { await showUserLocation() }
    }

    private var recenterButton: some View {
        Button {
            Task { await recenter() }
        } label: {
            Group {
                if viewModel.isFindingLocation {
                    ProgressView()
                } else {
                    Image(systemName: "location")
                        .font(.title2)
                        .foregroundStyle(Color.brand)
                }
            }
            .frame(width: 44, height: 44)
            .background(.regularMaterial, in: .circle)
        }
        .buttonStyle(.plain)
        .padding(12)
        .accessibilityLabel("Show my location")
        .accessibilityIdentifier("recenter")
    }

    private var confirmation: some View {
        VStack(spacing: 12) {
            // Always two single lines. If this panel changed height it would shift the map,
            // which would start another lookup, and so on without end.
            VStack(spacing: 2) {
                Group {
                    if let place = viewModel.place {
                        Text(place.name)
                    } else {
                        Text("Move the map to your stop")
                    }
                }
                .font(.headline)
                Text(verbatim: viewModel.place.map(\.detail).flatMap { $0.isEmpty ? nil : $0 } ?? " ")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .accessibilityElement(children: .combine)

            Button {
                if let place = viewModel.place { onPicked(place) }
            } label: {
                Text("Use This Place")
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.brandFill)
            .controlSize(.large)
            .disabled(viewModel.place == nil)
        }
        .padding()
        .background(.regularMaterial)
    }

    private func showUserLocation() async {
        await viewModel.findUser()
        guard !isMovingPin, !hasCenteredOnUser, !userMovedMap, let here = viewModel.userCoordinate else { return }
        hasCenteredOnUser = true
        moveCamera(to: here)
    }

    private func recenter() async {
        if viewModel.userCoordinate == nil { await viewModel.findUser() }
        guard let here = viewModel.userCoordinate else { return }
        moveCamera(to: here)
    }

    private func moveCamera(to coordinate: Coordinate) {
        let next = Self.region(around: coordinate, meters: Self.streetZoom)
        if reduceMotion {
            camera = next
        } else {
            withAnimation { camera = next }
        }
    }

    /// Close enough to pick a station exit, wide enough to see the street.
    private static let streetZoom = 800.0

    private static func region(around coordinate: Coordinate, meters: Double) -> MapCameraPosition {
        .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude),
            latitudinalMeters: meters,
            longitudinalMeters: meters
        ))
    }
}

/// The usual blue dot, drawn here so it stays blue on every iOS version.
private struct LocationDot: View {
    var body: some View {
        Circle()
            .fill(.blue)
            .frame(width: 16, height: 16)
            .overlay { Circle().stroke(.white, lineWidth: 3) }
            .shadow(radius: 1)
            .accessibilityLabel("Your location")
    }
}
