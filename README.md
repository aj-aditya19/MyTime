<div align="center">

<img src="app/platform_icons/icon_master_1024.png" alt="Time Tracker logo" width="120" />

# MyTime

**See how long you spend in every app and website, on your PC, phone and Chrome, all in one dashboard.**

[![Flutter](https://img.shields.io/badge/Flutter-Windows%20%2B%20Android-02569B?logo=flutter&logoColor=white)](https://flutter.dev/)
[![Chrome](https://img.shields.io/badge/Chrome-Extension%20MV3-4285F4?logo=googlechrome&logoColor=white)](https://developer.chrome.com/docs/extensions/)
[![Firebase](https://img.shields.io/badge/Firebase-Auth%20%2B%20Firestore-FFCA28?logo=firebase&logoColor=black)](https://firebase.google.com/)
[![Kotlin](https://img.shields.io/badge/Android-UsageStats%20(Kotlin)-7F52FF?logo=kotlin&logoColor=white)](https://kotlinlang.org/)

[Report a Bug](../../issues) · [Request a Feature](../../issues)

</div>

---

## 📑 Table of Contents

[Overview](#overview) · [Features](#features) · [How It Works](#how-it-works) · [Architecture](#architecture) · [Tech Stack](#tech-stack) · [Project Structure](#project-structure) · [Getting Started](#getting-started) · [Troubleshooting](#troubleshooting) · [Limits](#limits)

---

## Overview

MyTime tracks screen time on three kinds of devices and merges everything into one view. Sign in with the **same email and password** everywhere and the numbers come together.

| Part              | Runs on     | What it tracks                          |
| ----------------- | ----------- | --------------------------------------- |
| Windows app       | Your PC     | Every app in front, including games     |
| Android app       | Your phone  | Screen time per app                     |
| Chrome extension  | Chrome      | Time per website                        |

The Windows and Android apps share one Flutter codebase (`app/`).

---

## Features

| 📊 Tracking                                      | ☁️ Sync                                      | 🎯 Accuracy                                       |
| ------------------------------------------------ | -------------------------------------------- | ------------------------------------------------- |
| Real elapsed time, not "1 per tick"              | Email + password login (Firebase Auth)       | Stops counting when you are idle                  |
| Idle detection (1-15 min, adjustable)            | Today / 7 days / 30 days across all devices  | Fullscreen games keep counting without input      |
| Auto categories (Coding, Gaming, Browsing, ...)  | Full history is fetched on a new device      | Same device never shows twice                     |
| System tray, start with Windows                  | Category changes sync too                    | Only one copy of the app can count time           |

---

## How It Works

### The flow

```mermaid
flowchart LR
    W["Windows app<br/>checks the front window every second"] --> L1[("Local SQLite")]
    A["Android app<br/>reads Android's usage log"] --> S
    C["Chrome extension<br/>checks the active tab"] --> L2[("Browser storage")]
    L1 -->|sync every minute| S[("Firestore")]
    L2 -->|sync every 2 min| S
    S --> D1["PC dashboard"]
    S --> D2["Phone dashboard"]
    S --> D3["Chrome popup"]
```

Every device **writes only its own numbers** and **reads everyone's**. Each upload replaces the device's own record with absolute totals, so syncing twice never counts time twice.

<details>
<summary><b>🔍 How each part tracks</b></summary>

<br />

**Windows app**
- Every second it finds the window in front and adds the real elapsed time to that app.
- No keyboard/mouse for 2 minutes (adjustable) means idle, so counting stops.
- Fullscreen games (category *Gaming*) keep counting while idle, for gamepad play and cutscenes.
- The lock screen is never counted. Closing the window hides the app in the tray.

**Android app**
- Reads Android's own usage events (needs the **Usage access** permission).
- Nothing runs in the background: data is read and uploaded when the app is open.
- The phone keeps about a week of detail. Older days come from the cloud copy.

**Chrome extension**
- Counts the domain of the active tab while a Chrome window is focused and you are active.
- A tab playing audio keeps counting. Incognito windows are never tracked.

</details>

### One device = one entry

- **Windows** id comes from the Windows MachineGuid, **Android** id from ANDROID_ID. Logging in again or reinstalling on the same device gives the **same** id. The extension keeps a random id in its own storage.
- Records with the **same name and type** are shown as one device:
  - PC / phone copies are the same usage, so the **bigger** value is kept.
  - Chrome copies (re-installed extension) cover different time, so they are **added**.
- Websites are part of your PC's Chrome time, so they are **not added on top** of it.

---

## Architecture

### System overview

```mermaid
flowchart LR
    W["Flutter app<br/>Windows"] -->|REST| F
    P["Flutter app<br/>Android"] -->|REST| F
    X["Chrome extension"] -->|REST| F
    F["Firebase<br/>Auth + Firestore"]
```

All three talk to Firebase through plain REST calls (no native Firebase SDK), so the same code runs on Windows and Android and the extension needs no build step.

### Cloud data

```
users/{uid}/
   days/{date}_{deviceId}   day, deviceName, deviceType, apps { "chrome.exe": 4602 }   (seconds)
   devices/{deviceId}       mac, name, type  (windows | android | chrome)
   meta/categories          your category choices, e.g. an app set to "Gaming"
```

Firestore rules allow each user to read and write **only their own** `users/{uid}` folder.

---

## Tech Stack

- **App:** Flutter, `win32` (FFI), `sqflite_common_ffi` (SQLite), `fl_chart`, `window_manager`, `tray_manager`, `http`
- **Android native:** Kotlin, `UsageStatsManager` over a Flutter method channel
- **Extension:** JavaScript, Manifest V3 (service worker, alarms, idle, tabs, storage)
- **Backend:** Firebase Authentication (email/password) and Cloud Firestore

---

## Project Structure

```
MyTime/
├── app/                          # Flutter app (Windows + Android)
│   ├── lib/
│   │   ├── main.dart             # start-up, tray, login or dashboard
│   │   ├── config.dart           # your Firebase keys
│   │   ├── services/             # tracker, sync, local database, device id, Android usage
│   │   ├── cloud/                # Firebase login + Firestore (REST)
│   │   ├── data/repository.dart  # merges all devices into one view
│   │   ├── models/               # usage data model
│   │   ├── ui/                   # login, overview, apps, settings
│   │   └── tools/                # one-time duplicate repair tool (can be deleted)
│   ├── android_native/           # AndroidManifest.xml + MainActivity.kt to copy in
│   └── platform_icons/           # Windows and Android icons
├── chrome_extension/             # popup, background tracker, Firebase client
└── firebase/firestore.rules      # security rules
```

---

## Getting Started

**Prerequisites:** Flutter SDK, a Firebase project, Chrome. Windows build also needs Visual Studio 2022 with *Desktop development with C++*.

### 1. Firebase (once, free plan is enough)

1. Create a project at the [Firebase console](https://console.firebase.google.com).
2. **Authentication** → Sign-in method → enable **Email/Password**.
3. **Firestore Database** → Create database.
4. Firestore → **Rules** → paste `firebase/firestore.rules` → **Publish**.
5. **Project settings → General**: copy the **Project ID** and **Web API Key**.
6. Paste **both** into `app/lib/config.dart` and `chrome_extension/config.js`.

<details>
<summary><b>⚙️ Config files</b></summary>

<br />

```dart
// app/lib/config.dart
const kFirebaseApiKey = 'YOUR_WEB_API_KEY';
const kFirebaseProjectId = 'YOUR_PROJECT_ID';
```

```js
// chrome_extension/config.js
export const API_KEY = 'YOUR_WEB_API_KEY';
export const PROJECT_ID = 'YOUR_PROJECT_ID';
```

Both values are required. If one is missing, the login buttons stay disabled.

</details>

### 2. Windows app

```bash
cd app
flutter create --platforms=windows,android --project-name time_tracker .   # first time only
flutter pub get
flutter run -d windows
```

Release build: `flutter build windows --release`

### 3. Android app

1. Replace `android/app/src/main/AndroidManifest.xml` with `app/android_native/AndroidManifest.xml` (adds the **INTERNET** and usage-access permissions).
2. Replace `MainActivity.kt` in `android/app/src/main/kotlin/<your package>/` with `app/android_native/MainActivity.kt` (keep your own `package` line).
3. Build and install:
   ```bash
   flutter build apk --release
   ```
   APK: `build/app/outputs/flutter-apk/app-release.apk`
4. Open the app, sign in, tap **Allow**, and switch on *Usage access* for the app.

### 4. Chrome extension

1. Open `chrome://extensions` and enable **Developer mode**.
2. **Load unpacked** → select the `chrome_extension` folder.
3. Click the extension icon and sign in.

---

## Troubleshooting

| Problem                                         | Fix                                                                                       |
| ----------------------------------------------- | ----------------------------------------------------------------------------------------- |
| Login buttons are grey                          | Fill **both** `kFirebaseApiKey` and `kFirebaseProjectId` in `config.dart`                 |
| Android: `Failed host lookup` / no internet     | `AndroidManifest.xml` has no INTERNET permission. Replace it and reinstall                |
| App missing from the Usage access list          | The manifest also needs `PACKAGE_USAGE_STATS` (it is in the provided file)                |
| "Android setup incomplete" banner               | `MainActivity.kt` was not replaced, or its `package` line does not match your project     |
| Firestore "rules are blocking access"           | Publish the rules from step 1.4                                                           |
| A device appears twice                          | Settings → Devices → **Merge**, or run **Repair duplicates**                              |
| Time runs too fast                              | Several copies of the app are running. End all `time_tracker.exe` in Task Manager, start one |

---

## Limits

- iOS is not supported (iOS does not let apps read other apps' usage).
- Phone data uploads only while the app is open.
- `QUERY_ALL_PACKAGES` is not allowed on Google Play. It is fine for a personal APK.

---

## Author

Built by [**aj-aditya19**](https://github.com/aj-aditya19).