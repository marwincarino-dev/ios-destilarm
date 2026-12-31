import SwiftUI

@MainActor
@Observable
final class ProViewModel {
    enum Price: Equatable { case loading, ready(String), unavailable }
    enum Notice: Equatable { case pending, nothingToRestore, failed }

    private(set) var price = Price.loading
    private(set) var notice: Notice?
    private(set) var isWorking = false

    private let access: ProAccess
    private let onUnlocked: () -> Void

    init(access: ProAccess, onUnlocked: @escaping () -> Void = {}) {
        self.access = access
        self.onUnlocked = onUnlocked
    }

    var isPro: Bool { access.isPro }

    func loadPrice() async {
        guard !isPro else { return }
        price = .loading
        price = await access.price().map(Price.ready) ?? .unavailable
    }

    func buy() async {
        await work {
            switch try await self.access.purchase() {
            case .purchased, .cancelled: nil
            case .pending: .pending
            }
        }
    }

    func restore() async {
        await work { try await self.access.restore() ? nil : .nothingToRestore }
    }

    /// Also called when Pro arrives by itself, such as after an approval.
    func unlocked() {
        notice = nil
        onUnlocked()
    }

    private func work(_ action: () async throws -> Notice?) async {
        guard !isWorking else { return }
        isWorking = true
        notice = nil
        defer { isWorking = false }
        do { notice = try await action() } catch { notice = .failed }
    }
}

/// Explains Pro and sells it. Shown in a sheet, or pushed inside the alarm sheet.
struct ProView: View {
    @State private var viewModel: ProViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    init(access: ProAccess, onUnlocked: @escaping () -> Void = {}) {
        _viewModel = State(wrappedValue: ProViewModel(access: access, onUnlocked: onUnlocked))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                header
                VStack(alignment: .leading, spacing: 20) {
                    Benefit(
                        symbol: "mappin.and.ellipse",
                        title: "More saved places",
                        detail: "Keep every stop you use, not only Home and Office."
                    )
                    Benefit(
                        symbol: "square.grid.2x2",
                        title: "Home Screen widgets",
                        detail: "Switch a saved alarm on without looking for the app."
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !viewModel.isPro {
                    Text("Alarms for any place, Home and Office stay free.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                if typeSize.isAccessibilitySize { actions }
            }
            .padding(24)
        }
        .safeAreaInset(edge: .bottom) {
            // At the largest sizes fixed buttons would cover the text, so they scroll with it.
            if !typeSize.isAccessibilitySize { actions.padding().background(.bar) }
        }
        .navigationTitle("TripAlarm Pro")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadPrice() }
        .onChange(of: viewModel.isPro) { _, isPro in
            if isPro { viewModel.unlocked() }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: viewModel.isPro ? "checkmark.seal.fill" : "alarm.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Group {
                if viewModel.isPro { Text("Pro is unlocked") } else { Text("Pay once, keep it") }
            }
            .font(.title.bold())
            .accessibilityAddTraits(.isHeader)
            if !viewModel.isPro {
                Text("No subscription.").foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
    }

    private var actions: some View {
        VStack(spacing: 12) {
            if viewModel.isPro {
                Button { dismiss() } label: {
                    Text("Done").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.brandFill)
                .controlSize(.large)
                .accessibilityIdentifier("pro-done")
            } else {
                if let notice = viewModel.notice { ProNotice(notice: notice) }
                buyButton
                Button("Restore Purchase") { Task { await viewModel.restore() } }
                    .frame(minHeight: 44)
                    .disabled(viewModel.isWorking)
                    .accessibilityIdentifier("restore-purchase")
            }
        }
    }

    @ViewBuilder
    private var buyButton: some View {
        if viewModel.price == .unavailable {
            Text("The App Store cannot be reached. Check your connection and try again.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            Button { Task { await viewModel.loadPrice() } } label: {
                Text("Try Again").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        } else {
            Button { Task { await viewModel.buy() } } label: {
                Group {
                    if case .ready(let price) = viewModel.price, !viewModel.isWorking {
                        Text("Unlock for \(price)")
                    } else {
                        ProgressView().accessibilityLabel("Loading")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.brandFill)
            .controlSize(.large)
            .disabled(viewModel.isWorking || viewModel.price == .loading)
            .accessibilityIdentifier("pro-buy")
        }
    }
}

private struct Benefit: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @ScaledMetric(relativeTo: .title2) private var symbolWidth = 36

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct ProNotice: View {
    let notice: ProViewModel.Notice

    var body: some View {
        Text(message)
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .accessibilityIdentifier("pro-notice")
            .onAppear { AccessibilityNotification.Announcement(String(localized: message)).post() }
    }

    private var message: LocalizedStringResource {
        switch notice {
        case .pending: "Waiting for approval. Pro unlocks by itself once it is approved."
        case .nothingToRestore: "No earlier purchase was found for this Apple Account."
        case .failed: "That did not work. Check your connection and try again."
        }
    }
}

struct ProSheet: View {
    let access: ProAccess
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ProView(access: access)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }.accessibilityIdentifier("close-pro")
                    }
                }
        }
    }
}

/// Purchase status in Settings.
struct ProSection: View {
    @State private var viewModel: ProViewModel
    private let onShowPro: () -> Void

    init(access: ProAccess, onShowPro: @escaping () -> Void) {
        _viewModel = State(wrappedValue: ProViewModel(access: access))
        self.onShowPro = onShowPro
    }

    var body: some View {
        Section {
            if viewModel.isPro {
                LabeledContent("TripAlarm Pro") { Text("Unlocked") }
            } else {
                Button("Get TripAlarm Pro", action: onShowPro)
                    .accessibilityIdentifier("get-pro")
                Button("Restore Purchase") { Task { await viewModel.restore() } }
                    .disabled(viewModel.isWorking)
            }
        } footer: {
            if viewModel.isPro {
                EmptyView()
            } else if let notice = viewModel.notice {
                ProNotice(notice: notice)
            } else {
                Text("Adds more saved places and Home Screen widgets. One payment, no subscription.")
            }
        }
    }
}
