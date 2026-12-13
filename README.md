# Time Tracker (Flutter, Windows)

Tracks how long each app is in the foreground (Chrome, VS Code, ...) and shows it on a dashboard.

## Features
- Tracks the active window every second via Win32 (through `win32` + FFI)
- Pauses counting when you are idle (no keyboard/mouse; adjustable 1-15 min)
- SQLite storage (`usage.db` in the app support folder)
- Dashboard: today / 7 days / 30 days, category pie chart, top-apps bar chart, per-day chart, full app list
- Auto-categories (Coding, Browsing, ...) that you can change per app
- System tray: close button hides to tray, right-click for Open / Pause / Quit
- Optional "Start with Windows" (starts hidden in the tray)

## Prerequisites
- Flutter SDK (stable) with Windows desktop enabled: `flutter config --enable-windows-desktop`
- Visual Studio 2022 with the **Desktop development with C++** workload
- Run `flutter doctor` and make sure Windows is green

## Setup
This folder has `lib/`, `assets/` and `pubspec.yaml`. Generate the Windows runner around them:

```bash
mkdir time_tracker && cd time_tracker
flutter create --platforms=windows --project-name time_tracker .
# now copy lib/, assets/ and pubspec.yaml from this download over the generated ones
flutter pub get
flutter run -d windows
```

Release build:

```bash
flutter build windows --release
# output: build/windows/x64/runner/Release/time_tracker.exe
```

## Notes / limitations
- Windows Store (UWP) apps all show as "Windows apps (UWP)" because they run under `ApplicationFrameHost.exe`.
- Elevated (admin) windows can't be read from a non-admin process, so they're skipped.
- Chrome is tracked as one app. Per-site/per-tab tracking needs a Chrome extension or reading window titles - a good next feature.

## Structure
```
lib/
  main.dart                 window, tray, autostart, theme
  app_info.dart             friendly names, categories, colors, formatting
  services/
    win_foreground.dart     Win32: foreground app + idle time
    tracker.dart            1s polling loop, buffered writes
    database.dart           SQLite
  ui/
    dashboard.dart          charts + app list
    settings_dialog.dart    startup + idle limit
```
