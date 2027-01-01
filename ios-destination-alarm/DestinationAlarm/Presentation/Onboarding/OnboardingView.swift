import SwiftUI

/// A short first-run screen. The same content can be opened again from Settings.
struct OnboardingView: View {
    enum Mode {
        case firstRun
        case help
    }

    let mode: Mode
    let onFinished: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var widthClass

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    header
                    VStack(alignment: .leading, spacing: 20) {
                        OnboardingPoint(
                            symbol: "mappin.and.ellipse",
                            title: "Pick your stop",
                            detail: "Search for a place, or choose it on the map."
                        )
                        OnboardingPoint(
                            symbol: "clock",
                            title: "Choose when to wake",
                            detail: "A few minutes before you arrive, or at a distance."
                        )
                        OnboardingPoint(
                            symbol: "lock.iphone",
                            title: "Lock your phone",
                            detail: "Keep TripAlarm running. Do not swipe it closed."
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if typeSize.isAccessibilitySize { finishButton }
                }
                .padding(24)
                .frame(maxWidth: widthClass == .regular ? 480 : .infinity)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) {
                // At the largest sizes a fixed button would cover the text, so it scrolls with it.
                if !typeSize.isAccessibilitySize {
                    finishButton.padding().background(.bar)
                }
            }
            .navigationTitle(mode == .help ? "How TripAlarm works" : "TripAlarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if mode == .firstRun {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Skip", action: onFinished)
                            .accessibilityIdentifier("skip-onboarding")
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", action: onFinished)
                            .accessibilityIdentifier("close-onboarding")
                    }
                }
            }
        }
        .interactiveDismissDisabled(mode == .firstRun)
        .accessibilityIdentifier("onboarding")
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "alarm.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Wake before your stop")
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            Text("No account. Your trips stay on this iPhone.")
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var finishButton: some View {
        Button(action: onFinished) {
            Text(mode == .help ? "Done" : "Get Started")
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.brandFill)
        .controlSize(.large)
        .accessibilityIdentifier("get-started")
    }
}

private struct OnboardingPoint: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
