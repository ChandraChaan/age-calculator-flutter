import 'package:agecalculator/engine/admin_stats.dart';
import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/services/app_backend.dart';
import 'package:flutter/foundation.dart';

/// Where the owner's console stands.
enum AdminStage {
  /// Asking the backend who is signed in.
  checking,

  /// Nobody is signed in.
  signedOut,

  /// Signed in, but the backend does not list the account as an admin.
  notAdmin,

  /// Signed in as an admin: the dashboard is shown.
  admin,
}

/// What to tell the owner when a call fails.
String backendMessage(BackendException error) => switch (error) {
  BackendUnavailable() => 'This build has no backend.',
  BackendOffline() => 'No connection. Check the internet and try again.',
  BackendDenied() => 'Not allowed. This account is not an admin.',
  BackendFailed() => 'Something went wrong. Please try again.',
};

/// One tab's data: not asked for yet, loading, loaded or failed.
final class Loaded<T> {
  const Loaded({this.value, this.error, this.loading = false});

  final T? value;
  final String? error;
  final bool loading;

  Loaded<T> get asLoading => Loaded(value: value, loading: true);
}

/// The owner's console: who is signed in, and the three tabs' data.
///
/// The backend's security rules decide what an account may see; this class
/// only shows the result. A refused call (an account whose admin access was
/// removed, say) drops back to the "not an admin" page.
class AdminController extends ChangeNotifier {
  AdminController({
    required AdminBackend backend,
    DateTime Function() clock = DateTime.now,
  }) : _backend = backend,
       _clock = clock;

  final AdminBackend _backend;
  final DateTime Function() _clock;
  bool _disposed = false;

  AdminStage _stage = AdminStage.checking;
  AdminSession? _session;
  String? _error;
  bool _busy = false;

  Loaded<AdminStats> _stats = const Loaded();
  Loaded<List<FeedbackItem>> _feedback = const Loaded();
  Loaded<RemoteSettings> _settings = const Loaded();

  AdminStage get stage => _stage;
  AdminSession? get session => _session;

  /// The latest sign-in problem, if any.
  String? get error => _error;

  /// True while signing in, out or checking again.
  bool get busy => _busy;

  bool get offersTestSignIn => _backend.offersTestSignIn;

  Loaded<AdminStats> get stats => _stats;
  Loaded<List<FeedbackItem>> get feedback => _feedback;
  Loaded<RemoteSettings> get settings => _settings;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _apply(AdminSession? session) {
    _session = session;
    _stage = session == null
        ? AdminStage.signedOut
        : session.isAdmin
        ? AdminStage.admin
        : AdminStage.notAdmin;
  }

  Future<void> _gate(Future<AdminSession?> Function() call) async {
    if (_busy) return;
    _busy = true;
    _error = null;
    _notify();
    try {
      _apply(await call());
    } on BackendException catch (e) {
      _error = backendMessage(e);
      if (_stage == AdminStage.checking) _stage = AdminStage.signedOut;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Asks the backend who is signed in, with a fresh token.
  Future<void> open() => _gate(_backend.current);

  Future<void> signIn() => _gate(() async {
    // Backing out of the account picker leaves things as they were.
    return await _backend.signIn() ?? _session;
  });

  Future<void> signInForTesting(String email, String password) =>
      _gate(() => _backend.signInForTesting(email, password));

  /// After access was granted: fetches a new token and looks again.
  Future<void> checkAgain() => _gate(_backend.current);

  Future<void> signOut() => _gate(() async {
    await _backend.signOut();
    _clear();
    return null;
  });

  /// Signs out and removes the account, for one that is not an admin.
  Future<void> forgetAccount() => _gate(() async {
    await _backend.forgetAccount();
    _clear();
    return null;
  });

  void _clear() {
    _stats = const Loaded();
    _feedback = const Loaded();
    _settings = const Loaded();
  }

  /// Turns a failed call into a message; a refusal also closes the
  /// dashboard, because the account is no longer an admin.
  String _failed(BackendException error) {
    if (error is BackendDenied) {
      final session = _session;
      if (session != null) {
        _session = AdminSession(
          uid: session.uid,
          email: session.email,
          isAdmin: false,
        );
        _stage = AdminStage.notAdmin;
      }
    }
    return backendMessage(error);
  }

  Future<void> loadStats() async {
    if (_stats.loading) return;
    _stats = _stats.asLoading;
    _notify();
    try {
      final installs = await _backend.installs();
      _stats = Loaded(value: AdminStats.from(installs, now: _clock()));
    } on BackendException catch (e) {
      _stats = Loaded(value: _stats.value, error: _failed(e));
    }
    _notify();
  }

  Future<void> loadFeedback() async {
    if (_feedback.loading) return;
    _feedback = _feedback.asLoading;
    _notify();
    try {
      _feedback = Loaded(value: await _backend.feedback());
    } on BackendException catch (e) {
      _feedback = Loaded(value: _feedback.value, error: _failed(e));
    }
    _notify();
  }

  /// Marks a note done or open and stores the owner's private note.
  /// Returns a message when that failed.
  Future<String?> updateFeedback(
    FeedbackItem item, {
    required bool done,
    required String note,
  }) async {
    try {
      await _backend.updateFeedback(item.id, done: done, note: note);
      _replaceFeedback(item.id, item.copyWith(done: done, note: note));
      return null;
    } on BackendException catch (e) {
      final message = _failed(e);
      _notify();
      return message;
    }
  }

  /// Returns a message when that failed.
  Future<String?> deleteFeedback(FeedbackItem item) async {
    try {
      await _backend.deleteFeedback(item.id);
      _replaceFeedback(item.id, null);
      return null;
    } on BackendException catch (e) {
      final message = _failed(e);
      _notify();
      return message;
    }
  }

  void _replaceFeedback(String id, FeedbackItem? replacement) {
    final items = _feedback.value;
    if (items == null) return;
    _feedback = Loaded(
      value: [
        for (final item in items)
          if (item.id != id) item else ?replacement,
      ],
    );
    _notify();
  }

  Future<void> loadSettings() async {
    if (_settings.loading) return;
    _settings = _settings.asLoading;
    _notify();
    try {
      _settings = Loaded(value: await _backend.settings());
    } on BackendException catch (e) {
      _settings = Loaded(value: _settings.value, error: _failed(e));
    }
    _notify();
  }

  /// Publishes the remote settings. Returns a message when that failed.
  Future<String?> saveSettings(RemoteSettings settings) async {
    try {
      await _backend.saveSettings(settings);
      _settings = Loaded(value: settings);
      _notify();
      return null;
    } on BackendException catch (e) {
      final message = _failed(e);
      _notify();
      return message;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
