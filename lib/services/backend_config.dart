/// Where the optional backend lives (see docs/ADMIN.md).
///
/// The values come from `--dart-define-from-file=config/backend.json` at
/// build time. A build without them has no backend at all: no install
/// record, no feedback, no remote settings and no owner console, exactly as
/// before the backend existed.
final class BackendConfig {
  const BackendConfig({
    required this.apiKey,
    required this.appId,
    required this.projectId,
    this.messagingSenderId = '',
    this.googleServerClientId = '',
    this.statsDefaultOn = false,
    this.useEmulators = false,
    this.emulatorHost = '10.0.2.2',
    this.firestoreEmulatorPort = 8080,
    this.authEmulatorPort = 9099,
  });

  static const fromEnvironment = BackendConfig(
    apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_APP_ID'),
    projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
    messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    googleServerClientId: String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'),
    statsDefaultOn: bool.fromEnvironment('STATS_DEFAULT_ON'),
    useEmulators: bool.fromEnvironment('USE_EMULATORS'),
    emulatorHost: String.fromEnvironment(
      'EMULATOR_HOST',
      defaultValue: '10.0.2.2',
    ),
    firestoreEmulatorPort: int.fromEnvironment(
      'FIRESTORE_EMULATOR_PORT',
      defaultValue: 8080,
    ),
    authEmulatorPort: int.fromEnvironment(
      'AUTH_EMULATOR_PORT',
      defaultValue: 9099,
    ),
  );

  final String apiKey;
  final String appId;
  final String projectId;
  final String messagingSenderId;

  /// The "Web client" OAuth id of the Firebase project, which Google
  /// sign-in on Android needs to hand back an ID token.
  final String googleServerClientId;

  /// When false (the default) nothing is reported until the user answers
  /// "Share anonymous statistics?" with yes. When true, an install that has
  /// not answered is counted, and Settings offers the switch to turn it off.
  final bool statsDefaultOn;

  /// Talk to the local Firebase emulators instead of the real project.
  /// Only honoured in debug builds.
  final bool useEmulators;

  /// The computer running the emulators; 10.0.2.2 is how an Android
  /// emulator sees its host.
  final String emulatorHost;
  final int firestoreEmulatorPort;
  final int authEmulatorPort;

  bool get isConfigured =>
      apiKey.isNotEmpty && appId.isNotEmpty && projectId.isNotEmpty;
}
