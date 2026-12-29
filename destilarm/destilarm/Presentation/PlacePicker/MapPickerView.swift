import MapKit
import SwiftUI

@MainActor
@Observable
final class MapPickerViewModel {
    private(set) var place: Place?
    private var lookup: Task<Void, Never>?

    private let places: any PlaceSearching

    init(places: any PlaceSearching) {
        self.places = places
    }

    func moved(to coordinate: Coordinate) {
        place = nil
        lookup?.cancel()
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
    @State private var camera = MapCameraPosition.userLocation(fallback: .automatic)

    private let onPicked: (Place) -> Void

    init(places: any PlaceSearching, onPicked: @escaping (Place) -> Void) {
        _viewModel = State(wrappedValue: MapPickerViewModel(places: places))
        self.onPicked = onPicked
    }

    var body: some View {
        Map(position: $camera) {
            UserAnnotation()
        }
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .onMapCameraChange(frequency: .onEnd) { context in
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
        .safeAreaInset(edge: .bottom) { confirmation }
        .navigationTitle("Choose on map")
        .navigationBarTitleDisplayMode(.inline)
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
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityElement(children: .combine)

            Button {
                if let place = viewModel.place { onPicked(place) }
            } label: {
                Text("Use This Place").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.brandFill)
            .controlSize(.large)
            .disabled(viewModel.place == nil)
        }
        .padding()
        .background(.regularMaterial)
    }
}
