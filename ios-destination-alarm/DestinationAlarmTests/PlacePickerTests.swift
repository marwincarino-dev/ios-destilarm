import Foundation
import Testing
@testable import DestinationAlarm

@MainActor
@Suite("Picking a place")
struct PlacePickerTests {
    private let station = makeAlarm().place

    @Test("The placeholder shows at once, and only until the first results")
    func searchPhases() async {
        let places = StubPlaces()
        let model = PlaceSearchViewModel(places: places, onPicked: { _ in })
        let found = [PlaceSuggestion(id: "1", title: "Ayala Station", subtitle: "Makati")]

        model.query = "Aya"
        let first = Task { await model.search() }
        await Task.yield()
        #expect(model.phase == .searching)
        while !places.isWaiting { await Task.yield() }
        places.answer(found)
        await first.value
        #expect(model.phase == .results && model.suggestions == found)

        // Typing on keeps the results that are already there.
        model.query = "Ayala"
        let second = Task { await model.search() }
        while !places.isWaiting { await Task.yield() }
        #expect(model.phase == .results && model.suggestions == found)
        places.answer([])
        await second.value
        #expect(model.phase == .empty)
    }

    @Test("The map can find where the user is")
    func userLocation() async {
        let tracker = StubTracker()
        tracker.current = Track.sample(2_000, at: 0)
        let model = MapPickerViewModel(
            places: StubPlaces(), tracker: tracker, permissions: StubPermissions()
        )
        await model.findUser()
        #expect(model.userCoordinate == Track.point(metersAway: 2_000))
        #expect(!model.isFindingLocation)
    }

    @Test("A small move keeps the name, a large one looks up a new place")
    func movingThePin() async {
        let model = MapPickerViewModel(
            places: StubPlaces(), tracker: StubTracker(), permissions: StubPermissions(), original: station
        )
        let exit = Track.point(metersAway: 120)
        model.moved(to: exit)
        #expect(model.place == Place(name: station.name, detail: station.detail, coordinate: exit))

        // A nudge of a couple of metres keeps the corrected pin.
        model.moved(to: Track.point(metersAway: 122))
        #expect(model.place?.coordinate == exit)

        let elsewhere = Track.point(metersAway: 900)
        model.moved(to: elsewhere)
        #expect(model.place == nil)
        while model.place == nil { await Task.yield() }
        #expect(model.place?.name == "Looked up" && model.place?.coordinate == elsewhere)
    }

    @Test("A moved pin is what gets saved, under the user's own name")
    func savingAMovedPin() throws {
        let saved = makeAlarm(kind: .home, isSaved: true)
        let moved = Place(name: "Looked up", detail: "", coordinate: Track.point(metersAway: 900))

        let (edit, trip) = ProHarness().alarmSheet(.edit(saved), saved: [saved])
        edit.movePin(to: moved)
        edit.confirm()
        #expect(trip.library.saved.map(\.place) == [moved])
        #expect(trip.library.saved.map(\.id) == [saved.id])

        let (draft, _) = ProHarness().alarmSheet(.new(station, .instant))
        draft.movePin(to: moved)
        #expect(draft.customName == "Looked up")
        draft.customName = "Gym"
        draft.movePin(to: station)
        #expect(draft.customName == "Gym" && draft.place == station)
    }
}
