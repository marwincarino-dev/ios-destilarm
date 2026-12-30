# Notes for App Review

TripAlarm is an alarm for commuters. It rings before the user reaches a chosen stop. No account is needed.

**How to test**
1. Tap "Where to?", search for a place more than 1 km away, and tap Start Alarm. Allow location while using the app, and allow alarms.
2. Lock the iPhone and travel towards the place, or simulate a route. The alarm rings at the chosen distance or time.
3. To hear the alarm without travelling: Settings > Test Alarm. It rings after 5 seconds.

**Background location.** Used only between starting an alarm and stopping it, so the alarm can ring while the iPhone is locked. The app asks for "While Using" access only, shows the system location indicator, and shows a Live Activity with a Cancel button.

**Background audio.** Used only before iOS 26, where AlarmKit is not available. When the user reaches the stop, the app plays the alarm sound until it is stopped. It never plays silent audio to stay awake.

**AlarmKit.** Used on iOS 26 and later for the alarm, and for a backup alarm that rings if location is lost.
