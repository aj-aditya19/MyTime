import 'package:flutter/material.dart';

const categories = [
  'Coding',
  'Browsing',
  'Communication',
  'Entertainment',
  'Productivity',
  'Other',
];

const _defaultCategory = <String, String>{
  // coding
  'code.exe': 'Coding',
  'code - insiders.exe': 'Coding',
  'cursor.exe': 'Coding',
  'devenv.exe': 'Coding',
  'idea64.exe': 'Coding',
  'pycharm64.exe': 'Coding',
  'studio64.exe': 'Coding',
  'windowsterminal.exe': 'Coding',
  'cmd.exe': 'Coding',
  'powershell.exe': 'Coding',
  'pwsh.exe': 'Coding',
  // browsing
  'chrome.exe': 'Browsing',
  'msedge.exe': 'Browsing',
  'firefox.exe': 'Browsing',
  'brave.exe': 'Browsing',
  'opera.exe': 'Browsing',
  // communication
  'discord.exe': 'Communication',
  'whatsapp.exe': 'Communication',
  'telegram.exe': 'Communication',
  'slack.exe': 'Communication',
  'teams.exe': 'Communication',
  'ms-teams.exe': 'Communication',
  'zoom.exe': 'Communication',
  'outlook.exe': 'Communication',
  // entertainment
  'spotify.exe': 'Entertainment',
  'vlc.exe': 'Entertainment',
  'steam.exe': 'Entertainment',
  // productivity
  'winword.exe': 'Productivity',
  'excel.exe': 'Productivity',
  'powerpnt.exe': 'Productivity',
  'onenote.exe': 'Productivity',
  'notion.exe': 'Productivity',
  'notepad.exe': 'Productivity',
};

const _friendlyNames = <String, String>{
  'code.exe': 'VS Code',
  'code - insiders.exe': 'VS Code Insiders',
  'cursor.exe': 'Cursor',
  'devenv.exe': 'Visual Studio',
  'idea64.exe': 'IntelliJ IDEA',
  'pycharm64.exe': 'PyCharm',
  'studio64.exe': 'Android Studio',
  'windowsterminal.exe': 'Windows Terminal',
  'chrome.exe': 'Google Chrome',
  'msedge.exe': 'Microsoft Edge',
  'firefox.exe': 'Firefox',
  'brave.exe': 'Brave',
  'explorer.exe': 'File Explorer',
  'winword.exe': 'Word',
  'excel.exe': 'Excel',
  'powerpnt.exe': 'PowerPoint',
  'applicationframehost.exe': 'Windows apps (UWP)',
};

String defaultCategory(String exe) =>
    _defaultCategory[exe.toLowerCase()] ?? 'Other';

String displayName(String exe) {
  final key = exe.toLowerCase();
  final known = _friendlyNames[key];
  if (known != null) return known;
  var name = exe.endsWith('.exe') || exe.endsWith('.EXE')
      ? exe.substring(0, exe.length - 4)
      : exe;
  if (name.isEmpty) return exe;
  return name[0].toUpperCase() + name.substring(1);
}

Color categoryColor(String category) {
  switch (category) {
    case 'Coding':
      return const Color(0xFF4F46E5);
    case 'Browsing':
      return const Color(0xFF0EA5E9);
    case 'Communication':
      return const Color(0xFF10B981);
    case 'Entertainment':
      return const Color(0xFFF59E0B);
    case 'Productivity':
      return const Color(0xFFEC4899);
    default:
      return const Color(0xFF94A3B8);
  }
}

String fmtDuration(int seconds) {
  if (seconds < 60) return seconds <= 0 ? '0m' : '<1m';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  if (h == 0) return '${m}m';
  return '${h}h ${m.toString().padLeft(2, '0')}m';
}
