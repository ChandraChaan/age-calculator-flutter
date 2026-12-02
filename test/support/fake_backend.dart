import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/models/install_record.dart';
import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/services/app_backend.dart';

/// An in-memory [AppBackend] that records what the app sent.
class FakeAppBackend implements AppBackend {
  FakeAppBackend({this.settings = RemoteSettings.none});

  RemoteSettings settings;

  /// Thrown by every call when not null.
  BackendException? failure;

  int settingsFetches = 0;
  final reports = <InstallReport>[];
  final feedback = <(FeedbackDraft, InstallReport)>[];
  int deletions = 0;

  void _maybeFail() {
    final failure = this.failure;
    if (failure != null) throw failure;
  }

  @override
  Future<RemoteSettings> fetchSettings() async {
    settingsFetches++;
    _maybeFail();
    return settings;
  }

  @override
  Future<void> reportInstall(InstallReport report) async {
    _maybeFail();
    reports.add(report);
  }

  @override
  Future<void> sendFeedback(FeedbackDraft draft, InstallReport from) async {
    _maybeFail();
    feedback.add((draft, from));
  }

  @override
  Future<void> deleteMyData() async {
    _maybeFail();
    deletions++;
  }
}

/// An in-memory [AdminBackend]. Like the real one, the data calls are
/// refused unless the signed-in account is an admin.
class FakeAdminBackend implements AdminBackend {
  FakeAdminBackend({
    this.account,
    this.installRecords = const [],
    List<FeedbackItem> feedbackItems = const [],
    this.remote = RemoteSettings.none,
    this.offersTestSignIn = false,
  }) : feedbackItems = [...feedbackItems];

  /// The account [signIn] signs in as; null means the picker was closed.
  AdminSession? account;

  /// Who is signed in right now.
  AdminSession? signedIn;

  /// What granting access does: the next [current] sees this account.
  AdminSession? afterGrant;

  List<InstallRecord> installRecords;
  List<FeedbackItem> feedbackItems;
  RemoteSettings remote;

  /// Thrown by every call when not null.
  BackendException? failure;

  int forgotten = 0;
  int signOuts = 0;
  final saved = <RemoteSettings>[];
  (String, String)? testSignIn;

  @override
  bool offersTestSignIn;

  void _maybeFail() {
    final failure = this.failure;
    if (failure != null) throw failure;
  }

  void _adminOnly() {
    _maybeFail();
    if (signedIn?.isAdmin != true) throw const BackendDenied();
  }

  @override
  Future<AdminSession?> current() async {
    _maybeFail();
    if (signedIn != null && afterGrant != null) {
      signedIn = afterGrant;
      afterGrant = null;
    }
    return signedIn;
  }

  @override
  Future<AdminSession?> signIn() async {
    _maybeFail();
    if (account == null) return null;
    return signedIn = account;
  }

  @override
  Future<AdminSession?> signInForTesting(String email, String password) async {
    _maybeFail();
    testSignIn = (email, password);
    return signedIn = account;
  }

  @override
  Future<void> signOut() async {
    _maybeFail();
    signOuts++;
    signedIn = null;
  }

  @override
  Future<void> forgetAccount() async {
    _maybeFail();
    forgotten++;
    signedIn = null;
  }

  @override
  Future<List<InstallRecord>> installs() async {
    _adminOnly();
    return installRecords;
  }

  @override
  Future<List<FeedbackItem>> feedback() async {
    _adminOnly();
    return [...feedbackItems];
  }

  @override
  Future<void> updateFeedback(
    String id, {
    required bool done,
    required String note,
  }) async {
    _adminOnly();
    feedbackItems = [
      for (final item in feedbackItems)
        item.id == id ? item.copyWith(done: done, note: note) : item,
    ];
  }

  @override
  Future<void> deleteFeedback(String id) async {
    _adminOnly();
    feedbackItems = [
      for (final item in feedbackItems)
        if (item.id != id) item,
    ];
  }

  @override
  Future<RemoteSettings> settings() async {
    _adminOnly();
    return remote;
  }

  @override
  Future<void> saveSettings(RemoteSettings settings) async {
    _adminOnly();
    remote = settings;
    saved.add(settings);
  }
}

const ownerSession = AdminSession(
  uid: 'owner-uid',
  email: 'owner@example.test',
  isAdmin: true,
);

const guestSession = AdminSession(
  uid: 'guest-uid',
  email: 'guest@example.test',
  isAdmin: false,
);

InstallRecord installRecord(
  String id, {
  required DateTime firstSeen,
  DateTime? lastSeen,
  String version = '1.4.1',
  int build = 10,
  String lang = 'en',
}) => InstallRecord(
  id: id,
  firstSeen: firstSeen,
  lastSeen: lastSeen ?? firstSeen,
  version: version,
  build: build,
  lang: lang,
);

FeedbackItem feedbackItem(
  String id, {
  String text = 'Please add a yearly summary.',
  FeedbackKind kind = FeedbackKind.idea,
  bool done = false,
  String note = '',
  DateTime? at,
}) => FeedbackItem(
  id: id,
  installId: 'install-$id',
  at: at ?? DateTime.utc(2026, 6, 14, 9),
  kind: kind,
  text: text,
  lang: 'en',
  version: '1.4.1',
  build: 10,
  done: done,
  note: note,
);
