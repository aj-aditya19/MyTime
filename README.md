# Time Tracker

See how long you spend in each app and website, on **all your devices in one place**.

| Part                  | Runs on    | What it tracks                     |
| --------------------- | ---------- | ---------------------------------- |
| Windows app (Flutter) | your PC    | every app you use, including games |
| Android app (Flutter) | your phone | screen time per app                |
| Chrome extension      | Chrome     | time per website                   |

Sign in with the **same email and password** everywhere and the numbers come together.

---

## How it works (the flow)

```
 Windows app           Android app           Chrome extension
 checks the window     reads Android's       checks the active tab
 in front every        own usage log         every minute
 second
      |                     |                      |
      v                     v                      v
 saved on the PC       (stays on the phone)   saved in the browser
      |                     |                      |
      +----------- sync (about every 1-2 minutes) -+
                            |
                            v
                  Firebase (Firestore)
                  one private area per account
                            |
      +---------------------+---------------------+
      v                     v                     v
 dashboard on PC      dashboard on phone     popup in Chrome
 (all devices)        (all devices)          (all devices)
```

Every device only **writes its own numbers**. Every device **reads everyone's numbers**
and shows them together. Because nobody overwrites anybody else, syncing twice never
counts time twice.

---

## How each part tracks

**Windows app**

- Every second it checks which window is in front and adds the elapsed time to that app.
- It stops counting when you are idle (no keyboard/mouse for 2 minutes, you can change it).
- Fullscreen **games** (category _Gaming_) keep counting while idle, for gamepad play and cutscenes.
- The lock screen is never counted.
- Closing the window hides the app in the system tray. Only **one copy** can run and count.
- Data is stored in a small local database (SQLite) and uploaded every minute.

**Android app**

- Android already records which app was on screen. The app asks for **Usage access** and reads that log.
- Nothing runs in the background. Numbers are read and uploaded when you open the app.
- The phone only keeps about a week of detail. Older days come from the cloud copy.

**Chrome extension**

- Counts the website (domain) of the active tab, only while a Chrome window is focused and you are active.
- A tab that is playing sound keeps counting. Incognito windows are never tracked.
- Uploads every 2 minutes.

---

## What gets stored in the cloud

```
users/{your id}/
   days/{date}_{deviceId}   ->  day, deviceName, deviceType, apps { "chrome.exe": 4602, ... }  (seconds)
   devices/{deviceId}       ->  mac, name, type (windows | android | chrome)
   meta/categories          ->  your category choices (e.g. an app set to "Gaming")
```

Firestore rules make sure every user can read and write **only their own** folder.

---

## "Is this the same device?"

- **Windows** id = made from the Windows MachineGuid. **Android** id = made from ANDROID_ID.
  Logging in again or reinstalling the app on the same device gives the **same** id.
- Chrome cannot read hardware ids, so the extension keeps a random id in its own storage.
- The dashboard treats **same name + same type as one device**.
  - PC / phone copies are the same usage, so the **bigger** number is kept (never added).
  - Chrome copies come from a re-installed extension, so they are **added**.
- Websites are a breakdown of your PC's Chrome time, so they are **not added on top** of it.

---

## Setup

### 1. Firebase (once, free plan is enough)

1. Create a project at https://console.firebase.google.com
2. **Authentication** -> Sign-in method -> turn on **Email/Password**.
3. **Firestore Database** -> Create database.
4. Firestore -> **Rules** -> paste this and **Publish**:
   ```
   rules_version = '2';
   service cloud.firestore {
     match /databases/{database}/documents {
       match /users/{uid}/{document=**} {
         allow read, write: if request.auth != null && request.auth.uid == uid;
       }
     }
   }
   ```
5. **Project settings -> General**: copy the **Project ID** and **Web API Key**.
6. Paste **both** into `app/lib/config.dart` and `chrome_extension/config.js`.

### 2. Windows app

Needs Flutter and Visual Studio 2022 with "Desktop development with C++".

```bash
flutter create --platforms=windows,android --project-name time_tracker .
# copy app/lib, app/assets, app/pubspec.yaml into the project
flutter pub get
flutter run -d windows
```

Release exe: `flutter build windows --release`

### 3. Android app

1. Replace `android/app/src/main/AndroidManifest.xml` with `app/android_native/AndroidManifest.xml`
   (adds the INTERNET and usage-access permissions).
2. Replace `android/app/src/main/kotlin/<your package>/MainActivity.kt` with
   `app/android_native/MainActivity.kt`. Keep the first `package ...` line of your old file.
3. Copy `app/platform_icons/android/app/src/main/res/*` into `android/app/src/main/res/`.
4. Build the APK:
   ```bash
   flutter build apk --release
   ```
   File: `build/app/outputs/flutter-apk/app-release.apk`. Copy it to your phone and install it.
5. Open the app, sign in, tap **Allow** and switch on _Usage access_ for Time Tracker.

### 4. Chrome extension

1. Open `chrome://extensions` and turn on **Developer mode**.
2. **Load unpacked** and choose the `chrome_extension` folder.
3. Click the extension icon and sign in.

---

## If something goes wrong

| Problem                                  | Fix                                                                                            |
| ---------------------------------------- | ---------------------------------------------------------------------------------------------- |
| No login screen / sign-in button is grey | `kFirebaseApiKey` **and** `kFirebaseProjectId` must both be filled in `config.dart`            |
| Android says "no internet"               | `AndroidManifest.xml` is missing the INTERNET line. Replace it and reinstall                   |
| App is missing in Usage access list      | Same file: it needs the PACKAGE_USAGE_STATS line                                               |
| "Android setup incomplete" banner        | `MainActivity.kt` was not replaced, or its `package` line does not match                       |
| Same device shows twice                  | Settings -> Devices -> **Merge** / Delete, or **Repair duplicates**                            |
| Time runs too fast                       | Several copies of the app are running. End every `time_tracker.exe` in Task Manager, start one |
| Firestore "rules are blocking access"    | Publish the rules from step 1.4                                                                |

---

## Project layout

```
app/                       Flutter app (Windows + Android)
  lib/main.dart            start-up, window, tray, login or dashboard
  lib/config.dart          your Firebase keys
  lib/services/            tracker (Windows), Android usage, local database, sync, device id
  lib/cloud/               Firebase login + Firestore (plain REST calls)
  lib/data/repository.dart builds the merged view of all devices
  lib/ui/                  login, overview, apps list, settings
  lib/tools/               one-time repair tool for duplicate devices (can be deleted)
  android_native/          files to copy into the generated android folder
chrome_extension/          the browser extension (plain JavaScript)
firebase/firestore.rules   the security rules
```

## Limits

- iOS is not supported (iOS does not let apps read other apps' usage).
- Phone numbers upload only when the app is open.
- Android's `QUERY_ALL_PACKAGES` permission is not allowed on Google Play. It is fine for a personal APK.
