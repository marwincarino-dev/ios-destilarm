import SwiftUI

@MainActor
@Observable
final class PlaceSearchViewModel {
    enum Phase: Equatable {
        case idle, searching, results, empty
    }

    var query = ""
    private(set) var suggestions: [PlaceSuggestion] = []
    private(set) var phase = Phase.idle
    private(set) var resolvingID: String?
    var couldNotOpen = false

    private let places: any PlaceSearching
    private let onPicked: (Place) -> Void

    init(places: any PlaceSearching, onPicked: @escaping (Place) -> Void) {
        self.places = places
        self.onPicked = onPicked
    }

    /// Run by the view for each query and cancelled when the query changes.
    func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            suggestions = []
            phase = .idle
            return
        }
        if suggestions.isEmpty { phase = .searching }
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        let found = await places.suggestions(for: text)
        guard !Task.isCancelled else { return }
        suggestions = found
        phase = found.isEmpty ? .empty : .results
    }

    func choose(_ suggestion: PlaceSuggestion) {
        guard resolvingID == nil else { return }
        resolvingID = suggestion.id
        Task {
            let place = await places.place(for: suggestion)
            resolvingID = nil
            if let place { onPicked(place) } else { couldNotOpen = true }
        }
    }
}

struct PlaceSearchView: View {
    @State private var viewModel: PlaceSearchViewModel
    @State private var isSearchPresented = true

    private let onMap: () -> Void

    init(places: any PlaceSearching, onMap: @escaping () -> Void, onPicked: @escaping (Place) -> Void) {
        _viewModel = State(wrappedValue: PlaceSearchViewModel(places: places, onPicked: onPicked))
        self.onMap = onMap
    }

    var body: some View {
        List {
            Button("Choose on map", systemImage: "map") {
                closeSearch()
                onMap()
            }
                .frame(minHeight: 44)

            ForEach(viewModel.suggestions) { suggestion in
                Button {
                    closeSearch()
                    viewModel.choose(suggestion)
                } label: {
                    HStack {
                        SuggestionText(title: suggestion.title, subtitle: suggestion.subtitle)
                        Spacer(minLength: 0)
                        if viewModel.resolvingID == suggestion.id { ProgressView() }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("suggestion")
            }

            switch viewModel.phase {
            case .searching:
                SuggestionSkeleton()
            case .empty:
                Text("No places found. Check your connection, try another name, or choose on the map.")
                    .foregroundStyle(.secondary)
            case .idle, .results:
                EmptyView()
            }
        }
        .listStyle(.plain)
        .navigationTitle("Where to?")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $viewModel.query,
            isPresented: $isSearchPresented,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Station, stop or address"
        )
        .autocorrectionDisabled()
        .task(id: viewModel.query) { await viewModel.search() }
        .alert("This place could not be opened", isPresented: $viewModel.couldNotOpen) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your connection and try again, or choose it on the map.")
        }
    }

    /// An active search bar stops the navigation stack from removing this screen later,
    /// which leaves a blank one behind.
    private func closeSearch() {
        isSearchPresented = false
    }
}

private struct SuggestionText: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

/// Stands in for suggestions while they load, at the same size so nothing jumps.
private struct SuggestionSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Lengths in characters. They differ so the rows look like real places.
    private static let rows = [(14, 30), (20, 24), (11, 34), (17, 27), (13, 31)]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(Self.rows, id: \.0) { title, subtitle in
                SuggestionText(
                    title: String(repeating: "x", count: title),
                    subtitle: String(repeating: "x", count: subtitle)
                )
                .lineLimit(1)
            }
        }
        .redacted(reason: .placeholder)
        .phaseAnimator(reduceMotion ? [1] : [1, 0.45]) { content, opacity in
            content.opacity(opacity)
        } animation: { _ in
            .easeInOut(duration: 0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowSeparator(.hidden)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Searching")
        .accessibilityIdentifier("suggestions-loading")
    }
}
