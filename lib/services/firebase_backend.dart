import 'dart:async';

import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/models/install_record.dart';
import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/services/app_backend.dart';
import 'package:agecalculator/services/backend_config.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Starts Firebase once, from the values compiled into this build, and
/// turns every failure into a [BackendException]. Nothing here runs in a
/// build without those values.
///
/// Two Firebase apps share the one project: the default one holds this
/// install's anonymous id, and `owner` holds the Google account signed in
/// on the owner's console. Keeping them apart means opening the console
/// never replaces or orphans the phone's install id.
final class FirebaseServices {
  FirebaseServices(this.config);

  /// How long any single call may take.
  static const timeout = Duration(seconds: 15);

  /// How long a call that waits for the person (choosing a Google
  /// account) may take.
  static const interactiveTimeout = Duration(minutes: 5);

  static const _ownerApp = 'owner';

  final BackendConfig config;
  Future<void>? _started;
  FirebaseApp? _owner;

  /// Debug builds may talk to the local emulators; release builds never do.
  bool get onEmulators => kDebugMode && config.useEmulators;

  /// This install's anonymous account.
  FirebaseAuth get auth => FirebaseAuth.instance;

  FirebaseFirestore get db => FirebaseFirestore.instance;

  /// The owner's Google account.
  FirebaseAuth get ownerAuth => FirebaseAuth.instanceFor(app: _owner!);

  FirebaseFirestore get ownerDb => FirebaseFirestore.instanceFor(app: _owner!);

  /// Runs [call] once Firebase is up, with a timeout and typed errors.
  Future<T> run<T>(
    Future<T> Function() call, {
    Duration limit = timeout,
  }) async {
    try {
      await _ready().timeout(timeout);
      return await call().timeout(limit);
    } on BackendException {
      rethrow;
    } on TimeoutException {
      throw const BackendOffline();
    } on FirebaseException catch (e) {
      // The code only: messages can carry document paths and account ids.
      debugPrint('Backend: call failed (${e.code})');
      throw switch (e.code) {
        'unavailable' ||
        'deadline-exceeded' ||
        'network-request-failed' => const BackendOffline(),
        'permission-denied' || 'unauthenticated' => const BackendDenied(),
        _ => const BackendFailed(),
      };
    } on Exception catch (e) {
      debugPrint('Backend: call failed (${e.runtimeType})');
      throw const BackendFailed();
    }
  }

  Future<void> _ready() {
    if (!config.isConfigured) throw const BackendUnavailable();
    return _started ??= _start().onError<Object>((error, stack) {
      // Try again on the next call instead of failing for good.
      _started = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<void> _start() async {
    final options = FirebaseOptions(
      apiKey: config.apiKey,
      appId: config.appId,
      projectId: config.projectId,
      messagingSenderId: config.messagingSenderId,
    );
    await Firebase.initializeApp(options: options);
    // A hot restart keeps the native apps alive.
    _owner = Firebase.apps.any((app) => app.name == _ownerApp)
        ? Firebase.app(_ownerApp)
        : await Firebase.initializeApp(name: _ownerApp, options: options);
    // Nothing is kept on disk: the app's own cache of the remote settings
    // is enough, and writes are small enough to simply retry next time.
    const settings = Settings(persistenceEnabled: false);
    db.settings = settings;
    ownerDb.settings = settings;
    if (onEmulators) {
      final host = config.emulatorHost;
      db.useFirestoreEmulator(host, config.firestoreEmulatorPort);
      ownerDb.useFirestoreEmulator(host, config.firestoreEmulatorPort);
      await auth.useAuthEmulator(host, config.authEmulatorPort);
      await ownerAuth.useAuthEmulator(host, config.authEmulatorPort);
    }
  }
}

const _fromServer = GetOptions(source: Source.server);

/// Firestore keeps times as `Timestamp`; the app works in UTC `DateTime`s.
DateTime _timeOf(Object? value) => value is Timestamp
    ? value.toDate().toUtc()
    : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

String _textOf(Object? value) => value is String ? value : '';

int _intOf(Object? value) => value is int ? value : 0;

/// [AppBackend] on Firebase: an anonymous account per install, and three
/// Firestore collections guarded by firestore.rules.
///
///  * `config/app`: the remote settings, readable without an account;
///  * `installs/{uid}`: version, build, language, first and last seen;
///  * `feedback/{auto}`: what the user typed, plus version and language.
final class FirebaseAppBackend implements AppBackend {
  FirebaseAppBackend(this._services);

  final FirebaseServices _services;

  @override
  Future<RemoteSettings> fetchSettings() => _services.run(() async {
    final doc = await _services.db
        .collection('config')
        .doc('app')
        .get(_fromServer);
    final data = doc.data();
    return data == null ? RemoteSettings.none : RemoteSettings.fromMap(data);
  });

  @override
  Future<void> reportInstall(InstallReport report) => _services.run(() async {
    final user = await _user();
    final doc = _services.db.collection('installs').doc(user.uid);
    final fields = <String, Object?>{
      'lastSeen': FieldValue.serverTimestamp(),
      'v': report.version,
      'build': report.build,
      'lang': report.lang,
    };
    // `firstSeen` is written once; the rules refuse to change it later.
    // (The rules treat an update of a missing document as a create, so
    // this has to look first.)
    final existing = await doc.get(_fromServer);
    if (existing.exists) {
      await doc.update(fields);
    } else {
      await doc.set({...fields, 'firstSeen': FieldValue.serverTimestamp()});
    }
  });

  @override
  Future<void> sendFeedback(FeedbackDraft draft, InstallReport from) =>
      _services.run(() async {
        final user = await _user();
        await _services.db.collection('feedback').add({
          'uid': user.uid,
          'at': FieldValue.serverTimestamp(),
          'kind': draft.kind.name,
          'text': draft.cleanText,
          'lang': from.lang,
          'v': from.version,
          'build': from.build,
          'done': false,
        });
      });

  @override
  Future<void> deleteMyData() => _services.run(() async {
    final user = _services.auth.currentUser;
    // Never reported and never sent feedback: there is nothing to delete.
    if (user == null) return;
    await _services.db.collection('installs').doc(user.uid).delete();
    final mine = await _services.db
        .collection('feedback')
        .where('uid', isEqualTo: user.uid)
        .get(_fromServer);
    for (final doc in mine.docs) {
      await doc.reference.delete();
    }
    await user.delete();
  });

  /// This install's account, made on first use. It has no name, e-mail or
  /// phone number: only a random id.
  Future<User> _user() async {
    final current = _services.auth.currentUser;
    if (current != null) return current;
    final created = await _services.auth.signInAnonymously();
    final user = created.user;
    if (user == null) throw const BackendFailed();
    return user;
  }
}

/// [AdminBackend] on Firebase. Signing in proves who the owner is; what
/// they may read and write is decided by firestore.rules (`isAdmin()`),
/// never by this class.
final class FirebaseAdminBackend implements AdminBackend {
  FirebaseAdminBackend(this._services);

  /// The most install records the overview reads at once.
  static const maxInstalls = 5000;

  /// The most feedback the inbox reads at once.
  static const maxFeedback = 200;

  final FirebaseServices _services;
  Future<void>? _googleReady;

  @override
  bool get offersTestSignIn => _services.onEmulators;

  @override
  Future<AdminSession?> current() => _services.run(_session);

  @override
  Future<AdminSession?> signIn() => _services.run(() async {
    final String? idToken;
    try {
      await (_googleReady ??= GoogleSignIn.instance.initialize(
        serverClientId: _services.config.googleServerClientId,
      ));
      final account = await GoogleSignIn.instance.authenticate();
      idToken = account.authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      debugPrint('Backend: Google sign-in failed (${e.code.name})');
      throw const BackendFailed();
    }
    if (idToken == null) throw const BackendFailed();
    await _services.ownerAuth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
    return _session();
  }, limit: FirebaseServices.interactiveTimeout);

  @override
  Future<AdminSession?> signInForTesting(String email, String password) =>
      _services.run(() async {
        if (!offersTestSignIn) throw const BackendDenied();
        await _services.ownerAuth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        return _session();
      });

  @override
  Future<void> signOut() => _services.run(() async {
    await _signOutOfGoogle();
    await _services.ownerAuth.signOut();
  });

  @override
  Future<void> forgetAccount() => _services.run(() async {
    final user = _services.ownerAuth.currentUser;
    try {
      // Removes the account record (and with it the name and e-mail).
      await user?.delete();
    } on FirebaseAuthException catch (e) {
      // An old session cannot delete itself; signing out still ends it.
      debugPrint('Backend: could not remove the account (${e.code})');
    }
    await _signOutOfGoogle();
    await _services.ownerAuth.signOut();
  });

  Future<void> _signOutOfGoogle() async {
    if (_googleReady == null) return;
    try {
      await GoogleSignIn.instance.signOut();
    } on GoogleSignInException {
      // Signing out of Firebase is what ends the session.
    }
  }

  @override
  Future<List<InstallRecord>> installs() => _services.run(() async {
    final found = await _services.ownerDb
        .collection('installs')
        .orderBy('lastSeen', descending: true)
        .limit(maxInstalls)
        .get(_fromServer);
    return [
      for (final doc in found.docs)
        InstallRecord(
          id: doc.id,
          firstSeen: _timeOf(doc.data()['firstSeen']),
          lastSeen: _timeOf(doc.data()['lastSeen']),
          version: _textOf(doc.data()['v']),
          build: _intOf(doc.data()['build']),
          lang: _textOf(doc.data()['lang']),
        ),
    ];
  });

  @override
  Future<List<FeedbackItem>> feedback() => _services.run(() async {
    final found = await _services.ownerDb
        .collection('feedback')
        .orderBy('at', descending: true)
        .limit(maxFeedback)
        .get(_fromServer);
    return [
      for (final doc in found.docs)
        FeedbackItem(
          id: doc.id,
          installId: _textOf(doc.data()['uid']),
          at: _timeOf(doc.data()['at']),
          kind: FeedbackKind.parse(doc.data()['kind']),
          text: _textOf(doc.data()['text']),
          lang: _textOf(doc.data()['lang']),
          version: _textOf(doc.data()['v']),
          build: _intOf(doc.data()['build']),
          done: doc.data()['done'] == true,
          note: _textOf(doc.data()['note']),
        ),
    ];
  });

  @override
  Future<void> updateFeedback(
    String id, {
    required bool done,
    required String note,
  }) => _services.run(
    () => _services.ownerDb.collection('feedback').doc(id).update({
      'done': done,
      'note': note,
    }),
  );

  @override
  Future<void> deleteFeedback(String id) => _services.run(
    () => _services.ownerDb.collection('feedback').doc(id).delete(),
  );

  @override
  Future<RemoteSettings> settings() => _services.run(() async {
    final doc = await _services.ownerDb
        .collection('config')
        .doc('app')
        .get(_fromServer);
    final data = doc.data();
    return data == null ? RemoteSettings.none : RemoteSettings.fromMap(data);
  });

  @override
  Future<void> saveSettings(RemoteSettings settings) => _services.run(
    () =>
        _services.ownerDb.collection('config').doc('app').set(settings.toMap()),
  );

  /// The signed-in account, with a token fetched just now so a claim
  /// granted a minute ago already counts.
  Future<AdminSession?> _session() async {
    final user = _services.ownerAuth.currentUser;
    if (user == null) return null;
    final token = await user.getIdTokenResult(true);
    var isAdmin = token.claims?['admin'] == true;
    if (!isAdmin) {
      // The other way in: a record nobody but the project owner can write.
      final record = await _services.ownerDb
          .collection('admins')
          .doc(user.uid)
          .get(_fromServer);
      isAdmin = record.exists;
    }
    return AdminSession(uid: user.uid, email: user.email, isAdmin: isAdmin);
  }
}

/// The Firebase-backed pair the app uses in a build made with Firebase
/// values. Nothing connects until the first call.
({AppBackend app, AdminBackend admin}) createFirebaseBackends(
  BackendConfig config,
) {
  final services = FirebaseServices(config);
  return (
    app: FirebaseAppBackend(services),
    admin: FirebaseAdminBackend(services),
  );
}
