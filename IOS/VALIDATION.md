# iOS validation

Run the commands below from the repository root.

## Project and host checks

```sh
python3 Scripts/check-ios-project.py
python3 Scripts/audit-pitch-dependencies.py
python3 Scripts/test-audit-pitch-dependencies.py
swift test --scratch-path .build/DSPBuild --configuration release --jobs 2
```

The project check regenerates the iOS project and verifies deterministic output, Watch isolation, app and UI test source membership, production flags, the shared scheme, microphone prompt, icon and bundled Pitchy license. After an intentional change to the generator or source inventory, run `python3 Scripts/generate-ios-project.py` and review both generated files.

With Swift 6, the project check also parses Swift syntax and runs offline checks for chromatic note round-trips across all 52 A4 settings, localized frequency entry, six guitar targets, octave warnings, history gaps and expiry, tuning direction, tap tempo, beat phase, visual transitions and validation of saved favorites. Audio scenarios exercise startup route loss, expected category changes, stale notifications, nested callbacks, inactivity, cancellation, late activation and media-service resets. These checks use controlled callbacks without opening an audio device.

The dependency audit checks both production projects. Its Mach-O fixture tests require a Mac with Xcode. To inspect a built app, pass `--bundle` and the path to its `.app` directory to the audit. The release SwiftPM suite requires macOS 15 or later and includes the [two known vocal vibrato regressions](../VALIDATION.md#known-failing-tests).

On Linux with Swift 6, run `python3 Scripts/check-ios-project.py` and `python3 Scripts/check-portable-core.py`. The portable core uses a test-only scalar dot product and excludes the AVFAudio-dependent production pipeline tests. These checks cannot typecheck Apple APIs or establish audio performance.

## Unsigned builds and simulator tests

```sh
xcodebuild -project WatchTunerIOS.xcodeproj -scheme WatchTunerIOS -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath .build/IOSDevice -jobs 2 CODE_SIGNING_ALLOWED=NO build
xcodebuild -project WatchTunerIOS.xcodeproj -scheme WatchTunerIOS -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/IOSSimulator -jobs 2 \
  CODE_SIGNING_ALLOWED=NO build-for-testing
```

In Xcode, select an iPhone or iPad simulator and choose **Product → Test**. To use the prebuilt products instead, set `SIMULATOR_UDID` to the selected simulator’s identifier and run

```sh
xcodebuild test-without-building -xctestrun .build/IOSSimulator/Build/Products/WatchTunerIOS_*.xctestrun \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -parallel-testing-enabled NO -jobs 2
```

Use a clean build directory with one matching manifest. The UI suite checks the idle tuner, synthetic A2 string comparisons, history opt-in and clearing, profile resets, profile persistence, dismissing an unchanged frequency, choosing notes and octaves, persisting concert pitch, returning to fixed Hz, fractional tone entry, invalid drafts, tap tempo, saving, recalling and deleting a favorite, explicit playback and mode changes. It never starts microphone capture. The simulator runs the playback engine and beat clock with muted output.

## Physical iPhone and iPad checklist

- Enable history and cross a semitone boundary. Check for separate strokes at note changes and silence. Confirm that stopping, backgrounding and reference changes clear the graph. Check VoiceOver with and without recent input.
- Check portrait and landscape layouts, large Dynamic Type and VoiceOver. Verify spoken tuning direction and fractional tone values.
- Deny microphone access, enable it in Settings and return. Verify that audio waits for **Listen**. Try silence, clipping and profile changes while listening.
- Test rapid cancellation, Control Center, backgrounding, interruptions, media-service recovery and headphone disconnection during startup and playback. Confirm that playback never resumes by itself.
- Change A4 while playing a named note and again with a fixed Hz tone. Only the named note should follow the new reference. Return to 440 Hz and confirm the setting after relaunch.
- Compare measured pitch and generated tones with a trusted reference. Check low-frequency audibility, Bluetooth latency, click timing, visual alignment, battery use and thermals. Synthetic signals and muted simulator runs cannot validate microphone accuracy, speaker response or hardware timing.
