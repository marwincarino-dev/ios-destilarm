import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct TripActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            LockScreenTrip(attributes: context.attributes, state: context.state, isStale: context.isStale)
                .padding()
                .activityBackgroundTint(nil)
                .widgetURL(AppLink.trip)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.attributes.kind.symbolName)
                        .font(.title2)
                        .foregroundStyle(.orange)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.title).font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let time = context.state.timeRemaining, !context.state.isRinging {
                        Text(TripText.duration(time)).font(.headline).monospacedDigit()
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        TripStatusText(state: context.state, system: context.attributes.system)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        EndButton(isRinging: context.state.isRinging)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.isRinging ? "alarm.waves.left.and.right.fill" : "alarm.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("TripAlarm")
            } compactTrailing: {
                if let distance = context.state.distance, !context.state.isRinging {
                    Text(TripText.distance(distance, system: context.attributes.system))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            } minimal: {
                Image(systemName: "alarm.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("TripAlarm")
            }
            .widgetURL(AppLink.trip)
        }
    }
}

private struct LockScreenTrip: View {
    let attributes: TripActivityAttributes
    let state: TripActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: attributes.kind.symbolName)
                .font(.title2)
                .foregroundStyle(Color.brand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(attributes.title).font(.headline).lineLimit(1)
                TripStatusText(state: state, system: attributes.system)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .opacity(isStale ? 0.6 : 1)
            }
            Spacer(minLength: 4)
            EndButton(isRinging: state.isRinging)
        }
    }
}

private struct TripStatusText: View {
    let state: TripActivityAttributes.ContentState
    let system: DistanceSystem

    var body: some View {
        if state.isRinging {
            Text("Almost there")
        } else if state.isSearchingForSignal {
            Text("Looking for your location…")
        } else if let distance = state.distance {
            if let time = state.timeRemaining {
                Text("\(TripText.distance(distance, system: system)) left, about \(TripText.duration(time))")
            } else {
                Text("\(TripText.distance(distance, system: system)) left")
            }
        } else {
            Text("Looking for your location…")
        }
    }
}

private struct EndButton: View {
    let isRinging: Bool

    var body: some View {
        Button(intent: EndTripIntent()) {
            if isRinging { Text("Stop") } else { Text("Cancel") }
        }
        .tint(Color.brand)
    }
}
