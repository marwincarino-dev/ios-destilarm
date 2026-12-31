import SwiftUI

struct RingingView: View {
    let trips: TripController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Kept so the text does not vanish while the screen closes.
    @State private var title = ""

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "alarm.waves.left.and.right.fill")
                .font(.system(size: 72))
                .foregroundStyle(.tint)
                .symbolEffect(.bounce, options: .repeating, isActive: !reduceMotion)
                .accessibilityHidden(true)
            Text("Almost there")
                .font(.largeTitle.bold())
            Text(title)
                .font(.title2)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                Task { await trips.end() }
            } label: {
                Text("Stop Alarm")
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.brandFill)
            .accessibilityIdentifier("stop-alarm")
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .onAppear { title = trips.trip?.alarm.title ?? "" }
    }
}
