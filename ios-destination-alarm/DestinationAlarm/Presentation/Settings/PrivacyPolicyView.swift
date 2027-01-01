import SwiftUI

/// The privacy policy required in the app, matching the public App Store page.
struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Last updated: 1 January 2027")
                    .foregroundStyle(.secondary)
                Text("TripAlarm does not collect, sell or share your personal data. It has no account, no ads, no analytics and no server.")
                policy(
                    title: "Location",
                    body: "When you open the map, TripAlarm uses your location to show where you are. During a trip, it uses your location to work out how far you are from your stop, including while your iPhone is locked. This stops when the alarm is stopped or cancelled. Your location is used on your iPhone and is not sent to us."
                )
                policy(
                    title: "Saved places",
                    body: "The places and alarms you save are stored on your iPhone and may be part of your own iPhone or iCloud backup. Delete an alarm to remove its place, or delete the app to remove everything."
                )
                policy(
                    title: "Apple Maps",
                    body: "Searching for a place, showing a map and estimating travel time use Apple Maps. Those requests go to Apple and are covered by Apple's privacy policy."
                )
                Link("Apple's privacy policy", destination: URL(string: "https://www.apple.com/legal/privacy/")!)
                    .frame(minHeight: 44)
                policy(
                    title: "Purchases",
                    body: "TripAlarm Pro is bought through Apple, which handles the payment under its own privacy policy. We do not receive your name, email address or payment details. TripAlarm asks the App Store on your iPhone whether Pro was bought, and remembers the answer on your iPhone. Apple gives us sales reports that do not identify you."
                )
                policy(
                    title: "Permissions",
                    body: "You can change location, alarm and notification access at any time in the Settings app."
                )
                policy(title: "Contact", body: "mcarino.dev@gmail.com")
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("privacy-policy-page")
    }

    private func policy(title: LocalizedStringKey, body: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(body)
        }
        .accessibilityElement(children: .combine)
    }
}
