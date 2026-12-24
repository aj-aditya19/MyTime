import 'package:flutter/material.dart';

const categories = [
  'Coding',
  'Gaming',
  'Browsing',
  'Social',
  'Communication',
  'Entertainment',
  'Productivity',
  'Other',
];

// Keys are lowercase exe names (or lowercase window titles for apps whose
// process can't be read, e.g. games protected by anti-cheat).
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
  // gaming
  'gta5.exe': 'Gaming',
  'gtav.exe': 'Gaming',
  'playgtav.exe': 'Gaming',
  'grand theft auto v': 'Gaming',
  'grand theft auto v enhanced': 'Gaming',
  'gta5_enhanced.exe': 'Gaming',
  'steam.exe': 'Gaming',
  'epicgameslauncher.exe': 'Gaming',
  'launcherpatcher.exe': 'Gaming',
  'cs2.exe': 'Gaming',
  'csgo.exe': 'Gaming',
  'dota2.exe': 'Gaming',
  'valorant-win64-shipping.exe': 'Gaming',
  'fortniteclient-win64-shipping.exe': 'Gaming',
  'robloxplayerbeta.exe': 'Gaming',
  'minecraft.exe': 'Gaming',
  'eldenring.exe': 'Gaming',
  'rocketleague.exe': 'Gaming',
  'r5apex.exe': 'Gaming',
  'tslgame.exe': 'Gaming',
  'overwatch.exe': 'Gaming',
  // social (Android app labels and websites)
  'instagram': 'Social',
  'snapchat': 'Social',
  'facebook': 'Social',
  'reddit': 'Social',
  'tiktok': 'Social',
  'linkedin': 'Social',
  'x': 'Social',
  'instagram.com': 'Social',
  'facebook.com': 'Social',
  'reddit.com': 'Social',
  'x.com': 'Social',
  'twitter.com': 'Social',
  'linkedin.com': 'Social',
  'snapchat.com': 'Social',
  'tiktok.com': 'Social',
  // coding websites
  'github.com': 'Coding',
  'stackoverflow.com': 'Coding',
  'localhost': 'Coding',
  'leetcode.com': 'Coding',
  // entertainment websites / phone apps
  'youtube.com': 'Entertainment',
  'netflix.com': 'Entertainment',
  'youtube': 'Entertainment',
  'netflix': 'Entertainment',
  'youtube music': 'Entertainment',
  'prime video': 'Entertainment',
  'hotstar': 'Entertainment',
  // communication websites / phone apps
  'mail.google.com': 'Communication',
  'web.whatsapp.com': 'Communication',
  'gmail': 'Communication',
  'messages': 'Communication',
  'phone': 'Communication',
  // productivity websites
  'docs.google.com': 'Productivity',
  'drive.google.com': 'Productivity',
  'notion.so': 'Productivity',
  // browsing
  'chrome': 'Browsing',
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
  'gta5.exe': 'GTA V',
  'gtav.exe': 'GTA V',
  'playgtav.exe': 'GTA V',
  'gta5_enhanced.exe': 'GTA V',
  'grand theft auto v': 'GTA V',
  'grand theft auto v enhanced': 'GTA V',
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

String defaultCategory(String app) =>
    _defaultCategory[app.toLowerCase()] ?? 'Other';

String displayName(String app) {
  final known = _friendlyNames[app.toLowerCase()];
  if (known != null) return known;
  // websites keep their domain as the name
  if (app.contains('.') && !app.contains(' ') && !app.toLowerCase().endsWith('.exe')) {
    return app;
  }
  var name = app.toLowerCase().endsWith('.exe')
      ? app.substring(0, app.length - 4)
      : app;
  if (name.isEmpty) return app;
  return name[0].toUpperCase() + name.substring(1);
}

Color categoryColor(String category) {
  switch (category) {
    case 'Coding':
      return const Color(0xFF4F46E5);
    case 'Gaming':
      return const Color(0xFFEF4444);
    case 'Browsing':
      return const Color(0xFF0EA5E9);
    case 'Social':
      return const Color(0xFF14B8A6);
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
