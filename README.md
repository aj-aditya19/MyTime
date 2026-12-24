# TimeTracker - Windows + Android + Chrome, synced with Firebase

One account (email + password) for all three:

| Part                             | What it tracks                     | Folder              |
| -------------------------------- | ---------------------------------- | ------------------- |
| Windows app (Flutter)            | every app in front, incl. games    | `app/`              |
| Android app (Flutter, same code) | screen time per app (Usage Access) | `app/`              |
| Chrome extension                 | time per website                   | `chrome_extension/` |

Every device uploads its own totals to Firestore. Every device can then show
**all devices together** (or one device at a time), for Today / 7 days / 30 days.
Sign in on a new device and the full history is fetched from the cloud.

---

## 1. Firebase setup (5 minutes, free Spark plan is enough)

1. https://console.firebase.google.com -> **Add project**.
2. **Build -> Authentication -> Get started -> Sign-in method -> Email/Password -> Enable**.
3. **Build -> Firestore Database -> Create database** (production mode, pick a nearby region, e.g. asia-south1).
4. Firestore -> **Rules** tab -> paste `firebase/firestore.rules` -> **Publish**.
5. **Project settings (gear) -> General**: copy **Project ID** and **Web API Key**.
   (If no Web API Key is shown: "Your apps" -> add a Web app -> copy the `apiKey`.)
6. Paste them into BOTH:
   - `app/lib/config.dart`
   - `chrome_extension/config.js`

> The apps talk to Firebase over its REST API (no native Firebase SDK), so the
> same code runs on Windows and Android and the extension needs no build step.
> If you restricted the API key in Google Cloud, allow "Identity Toolkit API" and
> "Token Service API" and do not add HTTP-referrer restrictions.

## 2. Windows + Android app

Needs Flutter (stable 3.24 or newer). Windows also needs Visual Studio 2022
("Desktop development with C++").

```bash
mkdir time_tracker && cd time_tracker
flutter create --platforms=windows,android --project-name time_tracker .
# copy over the generated project:  app/lib  app/assets  app/pubspec.yaml
# Windows icon: platform_icons/windows/runner/resources/app_icon.ico -> windows/runner/resources/
flutter pub get
flutter run -d windows
```

### Android extras (one time)

1. Replace `android/app/src/main/kotlin/.../MainActivity.kt` with
   `android_native/MainActivity.kt` (keep your own `package ...` line).
2. Add the 3 permission lines from `android_native/AndroidManifest_additions.xml`
   to `android/app/src/main/AndroidManifest.xml` (and the `xmlns:tools` attribute).
3. Copy `platform_icons/android/app/src/main/res/*` into `android/app/src/main/res/`.
4. `flutter run -d <your phone>` or `flutter build apk --release`.
5. On first launch tap **Allow** in the banner and enable _Usage access_ for TimeTracker.

## 3. Chrome extension

1. Open `chrome://extensions`, switch on **Developer mode**.
2. **Load unpacked** -> select the `chrome_extension` folder.
3. Click the extension icon -> sign in with the same email and password.

Tip: pin it to the toolbar. The tab icon in the popup opens a bigger view.

---

## How sync works

- Each device writes its own document `users/{uid}/days/{day}_{deviceId}` containing
  `{ app: seconds }`. It overwrites only its own document with absolute totals, so
  syncing twice never double counts.
- Windows: pushes today + yesterday every minute; the first time you sign in it
  uploads your whole local history.
- Android: reads the last 7 days from the OS and uploads them; older days are
  already in the cloud from earlier syncs (phones only keep about a week).
- Chrome: tracks the focused tab's site, uploads every 2 minutes.
- Category changes (e.g. set an app to Gaming) are stored in the cloud too.

## Notes and limits

- Chrome counts only while a Chrome window is focused and you are active (or a tab
  is playing audio). Incognito windows are never tracked.
- Android: Google Play restricts `QUERY_ALL_PACKAGES`; fine for personal use,
  but remove it if you ever publish (app names then fall back to package names).
- Sign-in tokens are kept in the app's local database / extension storage.
- Email addresses are not verified; password reset emails work.
- iOS is not supported (iOS does not allow reading other apps' usage).
- Windows: fullscreen games keep counting without keyboard input (gamepad, cutscenes),
  and anti-cheat protected games are tracked by their window title.
