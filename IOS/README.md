# Watch Tuner for iOS

Watch Tuner runs independently on iPhone and iPad with iOS 18 or later. Open `WatchTunerIOS.xcodeproj` and select the **WatchTunerIOS** scheme.

## Tuner

Tap **Listen**, allow microphone access and sing one note or play one string or key. Choose **Vocals** (the default), **Piano** or **Guitar** in Settings. The app remembers your profile.

The display shows the measured frequency, nearest equal-tempered note, reference frequency and deviation in cents. Concert pitch starts at A4 = 440 Hz. **In tune** means less than five cents from the reference in either direction. At five cents or more, **Flat** means below the reference and **Sharp** means above it. VoiceOver reads the direction and cents with the note.

With **Piano**, release the pedal and let the attack settle. The tuner checks the lower partials to reduce sharp readings on bass notes. It still uses equal temperament, without a piano stretch curve. For any profile, the tuner checks for a weak fundamental when the second harmonic dominates. Ringing strings, hum or strong vocal vibrato can still give a wrong octave or no reading.

With **Guitar**, leave **String** on **Auto** to follow the nearest note, or choose a standard open string from 6 (E2) to 1 (E4). The large note still shows what the tuner hears. The reference and cents now compare it with your target. Beyond ±50 cents, a warning replaces the meter. If the reading is about an octave off, check the string and pluck again before tightening. Changing profiles returns to Auto.

Silence, uncertain pitch and overload clear the reading. If you denied microphone access, choose **Open microphone settings**, allow access and return to tap **Listen**. Tone and Metronome work without microphone access.

Switch on **Pitch history** for a rolling ten-second view of cents above and below the reference. The center line is in tune. Breaks mark silence, overload, uncertain input, a change of note or a pitch outside the meter. VoiceOver reports the range. The trace uses only recent display values in memory. Stopping, switching modes, entering the background, disabling history or changing the profile, string or concert pitch clears it. No audio or pitch history is saved.

## Concert pitch

In **Settings → Reference**, set A4 from 415 to 466 Hz in 1 Hz steps, or select 432, 440 or 442 Hz. The equal-tempered note, cents, guitar targets and named tones follow this choice. A named tone already playing changes pitch. Entered Hz and Hz presets stay fixed. This setting has no effect on the microphone, detection range or measured Hz.

The Watch has its own A4 control in Tuner settings. Each app saves the setting locally. Watch Tone always plays fixed Hz.

## Tone

Use **Choose note** and **Octave** for chromatic tones from C1 through B7. Changing the octave retunes a selected note. Tap **Play tone** to start. You can change notes during playback.

For a fixed frequency, enter 20–8,000 Hz and tap **Apply frequency** or **Play tone**. Valid entries round to the nearest 0.01 Hz. You can also use the logarithmic slider, 1 Hz stepper or presets. Each of these switches back to fixed Hz. Switching modes discards an uncommitted draft. If an output route cannot generate the selected frequency, the app keeps your selection and stops playback.

## Metronome

Set 30–240 BPM, 1–8 beats per bar and an optional first-beat accent. To match a tempo by ear, tap **Tap tempo** at least twice. The app averages the last four intervals or as many as are available, then rounds to a whole BPM within range. A three-second pause, manual tempo edit or mode change clears the tap history.

Tap **Start metronome** to play. You can tap a new tempo during playback without restarting the beat. Clicks follow the audio sample clock. The visual indicator follows rendered beats and may lag the sound. There are no beat haptics.

While stopped, open **Favorites** to save the current BPM, beats per bar and accent under a unique name of up to 40 characters. Tap a favorite to load it silently and clear the tap history. Use its trash button to delete it. Up to 20 favorites stay in local app preferences on this device.

## Audio and privacy

Only one mode runs at a time. **Stop**, **Cancel**, switching modes, entering the background, an interruption or losing the audio route ends the session. Disconnecting an output during startup cancels the pending start. While playing or listening, a route or format change also stops audio. Nothing restarts automatically.

Temporary inactivity, such as opening Control Center, preserves an engaged session. A pending start waits for the app to become active and for any prior fade, engine shutdown and session deactivation to finish. If media services fail, wait for the reset and start again explicitly.

Audio stays on the device. The app saves no recordings, has no background audio mode and uses no accounts, analytics or networking. Simulator playback is muted at the final output. Normal simulator tuning uses real microphone permission and input. Debug simulator UI tests can substitute a fixed A2 reading when you tap Listen.

## Limitations and attribution

Both apps use the same production Swift DSP sources and native Pitchy 4.1.0 McLeod adaptation. Historical detectors remain available to offline tests. See Settings → **Open-source licenses** for Pitchy’s MIT notice. The app also bundles `Pitchy-4.1.0-LICENSE.txt`. See [third-party notices and icon provenance](../THIRD_PARTY_NOTICES.md).

Bright vocals or periodic hum can produce a convincing wrong note or octave. Piano overtones can bias readings sharp. Input leveling normalizes the signal in software. It cannot improve the signal-to-noise ratio or calibrate microphone gain. Speaker response, tuning accuracy, latency and clock accuracy require physical hardware checks. See the [known vocal regressions](../VALIDATION.md#known-failing-tests).

## Build and test

Use Xcode 16 or later with an iOS 18 or later SDK. Select your signing team for a physical device. See [iOS validation](VALIDATION.md) for build commands, UI tests and the hardware checklist.
