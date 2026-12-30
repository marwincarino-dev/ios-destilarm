# Tests on a real iPhone

The simulator cannot prove these. Stay awake for the first few trips and set a second alarm.

## At home
- [ ] Settings > Test Alarm with the iPhone locked: normal, Silent mode, a Focus, and low volume.
- [ ] The same with headphones connected.
- [ ] Add both widgets. Switch a saved alarm on and off. Check them with VoiceOver, also on iOS 18.
- [ ] Refuse location, then alarms. The app should explain how to allow them.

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
