# Tests on a real iPhone

The simulator cannot prove these. Stay awake for the first few trips and set a second alarm.

## At home
- [ ] First launch shows the short welcome. Get Started and Skip both open Home. Settings > How TripAlarm works opens it again.
- [ ] Settings > Test Alarm with the iPhone locked: normal, Silent mode, a Focus, and low volume.
- [ ] The same with headphones connected.
- [ ] Add both widgets. Switch a saved alarm on and off. Check them with VoiceOver, also on iOS 18.
- [ ] Refuse location, then alarms. The app should explain how to allow them.

## TripAlarm Pro
Needs the product in App Store Connect and a Sandbox Apple Account (Settings > Developer on the iPhone).
- [ ] The purchase page shows the price in your own currency.
- [ ] Cancel the purchase. Nothing unlocks and no error is shown.
- [ ] Buy it. "Add another place" opens search, and both widgets unlock.
- [ ] Delete and reinstall the app, then Restore Purchase.
- [ ] Open the purchase page in Airplane Mode. It explains the problem and offers Try Again.
- [ ] Run the app from Xcode and start a trip, then refund the purchase in Debug > StoreKit > Manage Transactions. The alarm still rings, and saved places remain.

## On a commute
- [ ] Distance alarm, iPhone locked for the whole trip.
- [ ] Time alarm. Note how early or late it rang.
- [ ] Alarm started from the widget.
- [ ] A route with a tunnel or underground section.
- [ ] Low Power Mode on.
- [ ] A phone call or music during the trip.
- [ ] Battery used on a trip of an hour or more.
- [ ] One full trip on iOS 18, where the alarm plays through the app.

If an alarm rings early, late or not at all, note the time. The iPhone's log (subsystem `mpsc.tripalarm`) records why it rang, with distances but no places.
