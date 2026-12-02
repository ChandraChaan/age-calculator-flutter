import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/models/install_record.dart';
import 'package:agecalculator/models/remote_settings.dart';

/// Why a call to the backend failed. Never shown to users as raw text.
sealed class BackendException implements Exception {
  const BackendException();
}

/// This build has no backend (it was built without the Firebase values).
final class BackendUnavailable extends BackendException {
  const BackendUnavailable();
}

/// No connection, or the backend took too long.
final class BackendOffline extends BackendException {
  const BackendOffline();
}

/// The security rules refused the call.
final class BackendDenied extends BackendException {
  const BackendDenied();
}

/// Anything else.
final class BackendFailed extends BackendException {
  const BackendFailed();
}

/// The little the app itself does online. Every method throws a
/// [BackendException] on failure.
///
/// Events, dates of birth, contacts and calendars have no method here: they
/// cannot be sent because nothing takes them.
abstract interface class AppBackend {
  /// The owner's remote settings. Needs no account.
  Future<RemoteSettings> fetchSettings();

  /// Creates or refreshes this install's record.
  Future<void> reportInstall(InstallReport report);

  /// Sends a note to the developer, stamped with [from].
  Future<void> sendFeedback(FeedbackDraft draft, InstallReport from);

  /// Deletes this install's record, the feedback it sent and its random id.
  Future<void> deleteMyData();
}

/// The Google account signed in on the owner's console, and whether the
/// backend says it is an admin.
final class AdminSession {
  const AdminSession({required this.uid, required this.isAdmin, this.email});

  /// The account id to grant access to (docs/ADMIN.md).
  final String uid;
  final String? email;

  /// True when the account carries the `admin` claim or has a record in
  /// `admins/`. Only a hint for the screen: the security rules decide what
  /// the account can actually read and write.
  final bool isAdmin;

  @override
  bool operator ==(Object other) =>
      other is AdminSession &&
      other.uid == uid &&
      other.email == email &&
      other.isAdmin == isAdmin;

  @override
  int get hashCode => Object.hash(uid, email, isAdmin);
}

/// What the owner's console does online. Every method throws a
/// [BackendException] on failure; the reads and writes only succeed for an
/// account the security rules accept as an admin.
abstract interface class AdminBackend {
  /// True when a test account can sign in with an email and password
  /// (debug builds talking to the local emulators only).
  bool get offersTestSignIn;

  /// The signed-in account with a freshly fetched token, or null.
  Future<AdminSession?> current();

  /// Asks for a Google account. Null when the user backed out.
  Future<AdminSession?> signIn();

  /// Signs in an emulator test account; see [offersTestSignIn].
  Future<AdminSession?> signInForTesting(String email, String password);

  Future<void> signOut();

  /// Signs out and removes the account from the backend, so an account
  /// that is not an admin leaves no name or e-mail behind.
  Future<void> forgetAccount();

  /// Every install record, most recently seen first.
  Future<List<InstallRecord>> installs();

  /// The latest feedback, newest first.
  Future<List<FeedbackItem>> feedback();

  Future<void> updateFeedback(
    String id, {
    required bool done,
    required String note,
  });

  Future<void> deleteFeedback(String id);

  Future<RemoteSettings> settings();

  Future<void> saveSettings(RemoteSettings settings);
}
