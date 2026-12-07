# Flutter LiveKit Picture-in-Picture

Runnable companion code for the freeCodeCamp tutorial **How to Add Picture-in-Picture to a Flutter Video Call on Android and iOS**.

A minimal LiveKit video call that keeps playing in a picture-in-picture window when you leave the app:

- **Android:** the activity enters PiP on home, app switch, and back from the root route. Opening a file picker doesn't trigger it.
- **iOS (15+):** the remote WebRTC video is rendered natively into an AVKit PiP window. When there's no remote video, the window shows the participant's initials and name.

## Where things are

| File | What it does |
| --- | --- |
| `lib/call_service.dart` | The `CallService` interface the UI talks to |
| `lib/livekit_call_service.dart` | The LiveKit adapter and the PiP platform channels |
| `lib/active_call_controller.dart` | Owns the call so it outlives any screen |
| `lib/main.dart` | Join screen and call layout |
| `android/app/src/main/kotlin/com/example/pip_demo/MainActivity.kt` | Android PiP entry paths and suppression |
| `ios/Runner/CallPipController.swift` | iOS PiP controller, frame renderer and empty-state overlay |

## Requirements

- Flutter 3.44 or later
- A LiveKit server, for example a free [LiveKit Cloud](https://cloud.livekit.io) project
- An Android 8.0+ device or emulator, and/or an iPhone on iOS 15+ (PiP doesn't work in the iOS simulator)

## Run it

1. Create two access tokens for the same room with the [LiveKit CLI](https://docs.livekit.io/home/cli/):

   ```bash
   lk token create --api-key <key> --api-secret <secret> \
     --join --room pip-test --identity phone --valid-for 6h
   lk token create --api-key <key> --api-secret <secret> \
     --join --room pip-test --identity other --valid-for 6h
   ```

2. Run the app with the first token:

   ```bash
   flutter run \
     --dart-define=LK_URL=wss://<your-project>.livekit.cloud \
     --dart-define=LK_TOKEN=<first token>
   ```

   For iOS, open `ios/Runner.xcworkspace` in Xcode first, select your team under Signing & Capabilities, and change the bundle identifier.

3. Join the same room from a second device with the other token, either a second run of this app or [LiveKit Meet](https://meet.livekit.io) using its custom connection option.

4. Tap **Join**, wait for the other video, then:
   - Android: press home or back. Tap **Pick file** to check that the picker doesn't trigger PiP.
   - iOS: swipe home.

## Notes

- Impeller is disabled in `AndroidManifest.xml` for the Android emulator. You can remove that `meta-data` entry on a real device.
- iOS stops the local camera in the background unless the app has Apple's multitasking camera access entitlement, so the other side sees your camera paused while you're in PiP.
