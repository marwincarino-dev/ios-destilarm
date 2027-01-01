import SwiftUI

/// What the place being picked will be used for.
nonisolated enum PickPurpose: Hashable, Sendable {
    case instant
    case save(PlaceKind)
}

nonisolated enum AlarmDraft: Hashable, Sendable {
    case new(Place, PickPurpose)
    case edit(PlaceAlarm)
}

nonisolated enum Route: Hashable, Sendable {
    case search(PickPurpose)
    case map(PickPurpose)
    case trip
    case settings
    case privacy
}

nonisolated enum SheetRoute: Identifiable, Hashable, Sendable {
    case setAlarm(AlarmDraft)
    case pro
    var id: Self { self }
}

@MainActor
@Observable
final class AppCoordinator {
    var path: [Route] = []
    var sheet: SheetRoute?
    /// First launch, until Skip or Get Started.
    var isOnboarding: Bool
    /// The same explanation, opened later from Settings.
    var isShowingOnboardingHelp = false

    /// Where to go once the open sheet has closed. Changing the path while a sheet is
    /// closing leaves the old screens on top of the new one.
    @ObservationIgnored private var pathAfterSheet: [Route]?
    @ObservationIgnored private var sheetAfterSheet: SheetRoute?
    @ObservationIgnored private var pendingURL: URL?

    init(needsOnboarding: Bool = false) {
        isOnboarding = needsOnboarding
    }

    func open(_ url: URL) {
        guard url.scheme == AppLink.scheme else { return }
        if isOnboarding {
            pendingURL = url
            return
        }
        switch url.host() {
        case "new":
            go(to: [.search(.instant)])
        case "trip":
            go(to: [.trip])
        case "pro":
            showPro()
        default:
            break
        }
    }

    func showOnboardingHelp() { isShowingOnboardingHelp = true }

    func finishOnboarding() {
        isOnboarding = false
        isShowingOnboardingHelp = false
        guard let url = pendingURL else { return }
        pendingURL = nil
        open(url)
    }

    func pickPlace(for purpose: PickPurpose) { path = [.search(purpose)] }
    func chooseOnMap(for purpose: PickPurpose) { path.append(.map(purpose)) }
    func picked(_ place: Place, for purpose: PickPurpose) { sheet = .setAlarm(.new(place, purpose)) }
    func edit(_ alarm: PlaceAlarm) { sheet = .setAlarm(.edit(alarm)) }
    func showTrip() { path = [.trip] }
    func showSettings() { path = [.settings] }
    func showPrivacy() { path.append(.privacy) }

    func showPro() {
        guard sheet != .pro else { return }
        if sheet == nil {
            sheet = .pro
        } else {
            sheetAfterSheet = .pro
            sheet = nil
        }
    }

    /// Home shows the active trip at the top, so both end there.
    func alarmStarted() { go(to: []) }
    func alarmSaved() { go(to: []) }

    func sheetClosed() {
        if let next = sheetAfterSheet {
            sheetAfterSheet = nil
            sheet = next
        }
        guard let next = pathAfterSheet else { return }
        pathAfterSheet = nil
        show(next)
    }

    private func go(to next: [Route]) {
        if sheet == nil {
            show(next)
        } else {
            pathAfterSheet = next
            sheet = nil
        }
    }

    /// Returns to the root first, without animation. Replacing screens in one animated step
    /// leaves a blank one behind.
    private func show(_ next: [Route]) {
        guard path != next else { return }
        guard !path.isEmpty, !next.isEmpty else {
            path = next
            return
        }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { path = [] }
        Task { withTransaction(transaction) { path = next } }
    }

    func tripEnded() {
        if path.last == .trip { path.removeLast() }
    }
}
