# Notes for App Review

TripAlarm is an alarm for commuters. It rings before the user reaches a chosen stop. No account is needed.

**How to test**
1. On first launch, tap Get Started or Skip. Then tap "Where to?", search for a place more than a few kilometres away, and tap Start Alarm. Allow location while using the app, and allow alarms. The privacy policy is in Settings > Privacy Policy.
2. Lock the iPhone and travel towards the place, or simulate a route. The alarm rings at the chosen time, or at the chosen distance if that is also on.
3. To hear the alarm without travelling: Settings > Test Alarm. It rings after 5 seconds.

**In-app purchase.** TripAlarm Pro (`mpsc.tripalarm.pro`) is a one-time, non-consumable purchase. It unlocks saved places other than Home and Office, and both Home Screen widgets.
- To buy: Home > Add another place, or Settings > Get TripAlarm Pro.
- To restore: Settings > Restore Purchase, or the same button on the purchase page.
- Setting an alarm for any place is free and unlimited. The purchase never affects whether an alarm rings.
- To see the locked widgets, add one before buying. Tapping it opens the purchase page.

**Location.** Asked for the first time the map is opened, so it can show where the user is. Background location is used only between starting an alarm and stopping it, so the alarm can ring while the iPhone is locked. The app asks for "While Using" access only, shows the system location indicator during a trip, and shows a Live Activity with a Cancel button.

**Background audio.** Used only before iOS 26, where AlarmKit is not available. When the user reaches the stop, the app plays the alarm sound until it is stopped. It never plays silent audio to stay awake.

**AlarmKit.** Used on iOS 26 and later for the alarm, and for a backup alarm that rings if location is lost.
