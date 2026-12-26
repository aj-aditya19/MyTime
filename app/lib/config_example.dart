const kFirebaseApiKey = '';
const kFirebaseProjectId = '';

String? get firebaseConfigProblem {
  final missing = <String>[];

  if (kFirebaseApiKey.trim().isEmpty || kFirebaseApiKey == '') {
    missing.add('Firebase API Key');
  }

  if (kFirebaseProjectId.trim().isEmpty || kFirebaseProjectId == '') {
    missing.add('Firebase Project ID');
  }
  if (missing.isEmpty) {
    return 'Missing configuration: ${missing.join(', ')}';
  }

  return null;
}

bool get firebaseConfigured => firebaseConfigProblem == null;
