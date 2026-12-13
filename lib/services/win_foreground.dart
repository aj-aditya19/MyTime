import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Thin wrapper around the Win32 calls we need.
class WinForeground {
  /// Executable name of the window currently in front (e.g. `chrome.exe`),
  /// or null if it can't be determined (e.g. elevated/system windows).
  static String? activeExeName() {
    final hwnd = GetForegroundWindow();
    if (hwnd == 0) return null;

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
        final path = buf.toDartString();
        return path.split('\\').last;
      } finally {
        free(buf);
        free(size);
        CloseHandle(hProc);
      }
    } finally {
      free(pidPtr);
    }
  }

  /// Seconds since the last keyboard / mouse input.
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
