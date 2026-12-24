# Time Tracker app (Windows + Android)

Put your Firebase keys in `lib/config.dart` (BOTH `kFirebaseApiKey` and `kFirebaseProjectId`).

## Run
```bash
flutter pub get
flutter run -d windows
```

## Android (required, or login / usage access will not work)
1. Replace `android/app/src/main/AndroidManifest.xml` with `android_native/AndroidManifest.xml`
   -> adds INTERNET (login/sync) and PACKAGE_USAGE_STATS (makes the app appear in
   Settings > Usage access).
2. Replace `android/app/src/main/kotlin/<package>/MainActivity.kt` with
   `android_native/MainActivity.kt`, and make its first `package ...` line the same as before.
3. Uninstall the old app from the phone/emulator, then `flutter run`.
4. In the app tap **Allow** -> Settings -> Usage access -> Time Tracker -> ON.

## Device identity
The device id comes from Windows MachineGuid / Android ANDROID_ID, so logging in
again or reinstalling on the same device never creates a second device.
Settings -> "Devices on your account" lists every device and lets you delete extras.
