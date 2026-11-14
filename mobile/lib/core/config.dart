/// Build-time configuration.
///
/// Point the app at a server with:
///   flutter run --dart-define=API_URL=http://192.168.1.10:8000
/// The default targets the Android emulator's alias for the host machine.
abstract final class AppConfig {
  static const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8000');
  static const apiBase = '$apiUrl/api/v1';
  // Firebase push (optional). Supply all four with --dart-define to switch push on;
  // without them the app builds and runs normally and messages arrive on sync.
  // The values are in the Firebase console under Project settings > Your apps.
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static bool get pushConfigured =>
      firebaseApiKey.isNotEmpty && firebaseAppId.isNotEmpty && firebaseSenderId.isNotEmpty && firebaseProjectId.isNotEmpty;

  static const supportedLanguages = <String, String>{
    'en': 'English',
    'nyn': 'Runyankore',
    'sw': 'Kiswahili',
  };
}
