import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// What is currently in front of the user.
class ForegroundInfo {
  const ForegroundInfo(this.name, this.fullscreen);

  /// Executable name (`GTA5.exe`). If Windows refuses to tell us the exe
  /// (anti-cheat / protected processes), this is the window title instead.
  final String name;

  /// True for borderless / exclusive fullscreen windows (games, videos).
  final bool fullscreen;
}

/// Thin wrapper around the Win32 calls we need.
class WinForeground {
  static ForegroundInfo? active() {
    final hwnd = GetForegroundWindow();
    if (hwnd == 0) return null;

    // 1) normal path: exe name from the process
    // 2) fallback: window title (works even when anti-cheat like BattlEye
    //    blocks access to the game's process)
    final name = _exeName(hwnd) ?? _title(hwnd);
    if (name == null) return null;
    return ForegroundInfo(name, _isFullscreen(hwnd));
  }

  static String? _exeName(int hwnd) {
    final pidPtr = calloc<Uint32>();
    try {
      GetWindowThreadProcessId(hwnd, pidPtr);
      final pid = pidPtr.value;
      if (pid == 0) return null;

      final hProc = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
      if (hProc == 0) return null;

      final buf = wsalloc(MAX_PATH);
      final size = calloc<Uint32>()..value = MAX_PATH;
      try {
        final ok = QueryFullProcessImageName(hProc, 0, buf, size);
        if (ok == 0) return null;
        return buf.toDartString().split('\\').last;
      } finally {
        free(buf);
        free(size);
        CloseHandle(hProc);
      }
    } finally {
      free(pidPtr);
    }
  }

  static String? _title(int hwnd) {
    final len = GetWindowTextLength(hwnd);
    if (len <= 0) return null;
    final buf = wsalloc(len + 1);
    try {
      final n = GetWindowText(hwnd, buf, len + 1);
      if (n <= 0) return null;
      var t = buf.toDartString().trim();
      if (t.isEmpty) return null;
      if (t.length > 60) t = t.substring(0, 60);
      return t;
    } finally {
      free(buf);
    }
  }

  /// Window covers its whole monitor and has no title bar
  /// (borderless-windowed or exclusive fullscreen).
  static bool _isFullscreen(int hwnd) {
    final rect = calloc<RECT>();
    final mi = calloc<MONITORINFO>();
    try {
      // normal windows (even maximized ones) have a caption; games do not
      final style = GetWindowLongPtr(hwnd, GWL_STYLE);
      if ((style & WS_CAPTION) == WS_CAPTION) return false;

      if (GetWindowRect(hwnd, rect) == 0) return false;
      final hMon = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      if (hMon == 0) return false;
      mi.ref.cbSize = sizeOf<MONITORINFO>();
      if (GetMonitorInfo(hMon, mi) == 0) return false;

      final m = mi.ref.rcMonitor;
      final r = rect.ref;
      return r.left <= m.left &&
          r.top <= m.top &&
          r.right >= m.right &&
          r.bottom >= m.bottom;
    } finally {
      free(rect);
      free(mi);
    }
  }

  /// Seconds since the last keyboard / mouse input.
  /// (Gamepad input is NOT included - that's why fullscreen apps are exempt.)
  static double idleSeconds() {
    final info = calloc<LASTINPUTINFO>();
    try {
      info.ref.cbSize = sizeOf<LASTINPUTINFO>();
      if (GetLastInputInfo(info) == 0) return 0;
      final diff = (GetTickCount() - info.ref.dwTime) & 0xFFFFFFFF;
      return diff / 1000.0;
    } finally {
      free(info);
    }
  }
}
