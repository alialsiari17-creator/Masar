# Masar | مسار التركيز

Flutter Android app, package `org.masar.focus`, version `0.6.11+17`. It includes Flow, the native Android timer service, ten tappable timer visualizations with a single-column large-text layout on compact screens with announced selected states; settings switches stack at large text scales and the reminder field uses a shorter label, full-viewport expanded artwork, separate readable time digits, and safe-area controls.

Run `flutter pub get`, `flutter analyze --no-fatal-infos`, `flutter test`, then `flutter build apk --release --target-platform android-arm64`. Automated widget tests do not establish behavior on a physical phone; this build has not been tested on a physical device. GitHub Actions uses signing secrets only at build time.
