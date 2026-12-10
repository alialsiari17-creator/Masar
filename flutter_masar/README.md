# Masar | مسار التركيز

Flutter Android app, package `org.masar.focus`, version `0.6.23+30`. It includes Flow, the native Android timer service, ten tappable timer visualizations with a single-column large-text layout on compact screens with announced selected states; settings switches stack at large text scales and the reminder field uses a shorter label, full-viewport expanded artwork, separate readable time digits, and safe-area controls.

Run `flutter pub get`, `flutter analyze --no-fatal-infos`, `flutter test`, then `flutter build apk --release --target-platform android-arm64`. Automated widget tests do not establish behavior on a physical phone; this build has not been tested on a physical device. GitHub Actions uses signing secrets only at build time.

The timer status pill wraps its label inside compact layouts at large text scaling. The Flow widget test checks that this text remains within the pill bounds at 320×568 and 200% text scale. It also confirms a newly added Flow task appears in the editor and, after closing the editor, the home plan panel.


Short notification tones release audio focus after playback or when stopped. This native audio behavior still needs testing on a physical Android device.


The timer service now declares `specialUse` with a manifest subtype and a matching Android 14+ runtime type. A Flutter test checks the manifest/service contract. Google Play Console declarations and review remain required if distributing through Play; this is not a Play approval. No physical-device audio or background-lifecycle test was available.


## Optional workflow improvements in 0.6.24+31
Flow entries support up to 20 substeps and a short resume note. The Flow editor can save/apply a per-weekday template and export/import JSON via copy/paste. Session setup adds a first-step cue and resume note; completed session durations feed a simple recent-average duration chip. Focus sessions can record an interruption by pausing and then explicitly resuming; only aggregate count and elapsed interruption time are kept locally. A configurable post-session break prompt is optional and never starts a break without the user's tap.

These changes require CI analysis/widget tests and a new signed release before they are ready. Platform integrations, ambient audio, full theme palette, timer-motion controls, home-screen widget, and full Android DND/usage behavior are not included in this increment; this README describes scope, not a claim that a new APK has passed.
