import MapKit
import SwiftUI

struct TripView: View {
    let trips: TripController
    let preferences: AppPreferences

    var body: some View {
        if let trip = trips.trip {
            ScrollView {
                VStack(spacing: 24) {
                    TripMap(place: trip.alarm.place, radius: trip.alarm.trigger.distance)
                    figures(trip)
                    details(trip)
                }
                .padding()
            }
            .safeAreaInset(edge: .bottom) {
                Button(role: .destructive) {
                    Task { await trips.end() }
                } label: {
                    Text("Cancel Alarm").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("cancel-alarm")
                .padding()
                .background(.bar)
            }
            .navigationTitle(trip.alarm.title)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView(
                "No active alarm",
                systemImage: "alarm",
                description: Text("Start one from the home screen.")
            )
        }
    }

    private func figures(_ trip: ActiveTrip) -> some View {
        VStack(spacing: 4) {
            if let distance = trip.distance {
                Text(TripText.distance(distance, system: preferences.system))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("trip-distance")
            }
            if trip.isSearchingForSignal || trip.distance == nil {
                Label("Looking for your location…", systemImage: "location.slash")
                    .foregroundStyle(.secondary)
            } else if let time = trip.timeRemaining {
                Text("About \(TripText.duration(time)) left")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else {
                Text("The time left appears once you are moving")
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func details(_ trip: ActiveTrip) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(AlarmText.trigger(trip.alarm.trigger, system: preferences.system))
            } icon: {
                Image(systemName: "alarm")
            }
            if trip.isSearchingForSignal, let backup = trip.alarm.backupDate {
                Label("If your location does not return, the alarm rings at \(backup, format: .dateTime.hour().minute()).", systemImage: "clock.badge.checkmark")
            }
            Label("You can lock your phone. Do not swipe TripAlarm closed in the app switcher.", systemImage: "lock.iphone")
            LegacyVolumeNote()
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// iOS 18 to 25 only: says plainly what the alarm can and cannot do there.
struct LegacyVolumeNote: View {
    var body: some View {
        if #unavailable(iOS 26.0) {
            Label(
                "On this version of iOS the alarm plays at your media volume, even in Silent mode. If the app is closed, only a notification remains, and Silent mode can mute it.",
                systemImage: "speaker.wave.2"
            )
        }
    }
}

private struct TripMap: View {
    let place: Place
    let radius: Double?

    var body: some View {
        let center = CLLocationCoordinate2D(
            latitude: place.coordinate.latitude,
            longitude: place.coordinate.longitude
        )
        // Time-only alarms have no radius. A tight automatic camera can leave the map blank.
        let span = max(radius ?? 0, 400) * 3
        Map(initialPosition: .region(MKCoordinateRegion(
            center: center, latitudinalMeters: span, longitudinalMeters: span
        ))) {
            UserAnnotation()
            Marker(place.name, coordinate: center)
            if let radius {
                MapCircle(center: center, radius: radius)
                    .foregroundStyle(Color.brand.opacity(0.2))
                    .stroke(Color.brand, lineWidth: 1)
            }
        }
        .frame(height: 240)
        .clipShape(.rect(cornerRadius: 16))
        .accessibilityHidden(true)
    }
}
