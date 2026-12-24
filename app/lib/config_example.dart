const kFirebaseApiKey = 'YOUR_WEB_API_KEY';
const kFirebaseProjectId = 'YOUR_PROJECT_ID';

String? get firebaseConfigProblem {
  final missing = <String>[];
  if (kFirebaseApiKey.trim().isEmpty || kFirebaseApiKey == 'YOUR_WEB_API_KEY') {
    missing.add('kFirebaseApiKey');
  }
  if (kFirebaseProjectId.trim().isEmpty ||
      kFirebaseProjectId == 'YOUR_PROJECT_ID') {
    missing.add('kFirebaseProjectId');
  }
  if (missing.isEmpty) return null;
  return 'Still missing in lib/config.dart: ${missing.join(' and ')}';
}

bool get firebaseConfigured => firebaseConfigProblem == null;
