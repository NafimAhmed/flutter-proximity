# Proximity Card Scanner (Flutter / Android)

This is a source bundle and Windows setup script, not a compiled APK. The script generates Android Gradle scaffolding using your installed Flutter SDK and pins nfc_manager 4.4.0. No Flutter SDK is available in the authoring environment, so the app has not been compiled or device-tested.

## Windows setup

Clone this repository, open PowerShell inside it, and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\setup.ps1
cd proximity_card_scanner
flutter run
```

For an APK: `flutter build apk --release`. Output: `build/app/outputs/flutter-apk/app-release.apk`.

## Manual setup (any OS)

1. Run `flutter create --platforms=android proximity_card_scanner`.
2. Replace its `lib/main.dart` with the included file.
3. Run `flutter pub add nfc_manager:4.4.0` inside the new project.
4. Add `<uses-permission android:name="android.permission.NFC" />` and `<uses-feature android:name="android.hardware.nfc" android:required="false" />` immediately inside the root `manifest` element of `android/app/src/main/AndroidManifest.xml`, before `application`.
5. Remove or replace the generated counter-app widget test. Run `flutter analyze` and `flutter run` on a physical Android device.

## Operation

* Phone NFC: enable NFC in settings, start a scan and hold a supported HF tag against the phone. The app displays the Android-reported UID in hex, decimal in reported byte order, and NFC technologies. Scan stops after one tag or 20 seconds. A failed scan cannot establish the card's frequency.
* USB reader: use an OTG-compatible keyboard-emulating USB HID reader that supports the specific card's protocol (e.g. EM4100 or HID Prox). Tap the field and scan a card. A reader configured to send Enter submits automatically; otherwise use Capture ID. The app accepts keyboard/manual input and does not verify USB device identity or frequency. It preserves leading zeros and does not reinterpret reader-specific ID formats.
* History holds up to 100 reads in memory; clearing history or restarting the app removes them. Clipboard copies IDs on request. No network or storage permissions required by this code.
* UID values may differ in byte order, formatting, or randomness between cards/readers. UID alone must not be used as secure authentication.

## Verification on target device

Check NFC enabled/disabled, known compatible NFC card, timeout and cancellation, external reader with and without Enter, leading zero preservation, history and copy. Confirm external reader protocol with the card supplier.

References: https://pub.dev/packages/nfc_manager ; https://pub.dev/documentation/nfc_manager/latest/nfc_manager_android/NfcTagAndroid-class.html
