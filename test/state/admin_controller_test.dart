import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/services/app_backend.dart';
import 'package:agecalculator/state/admin_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_backend.dart';

void main() {
  final now = DateTime.utc(2026, 6, 15, 6, 30);

  AdminController controllerFor(FakeAdminBackend backend) {
    final controller = AdminController(backend: backend, clock: () => now);
    addTearDown(controller.dispose);
    return controller;
  }

  group('the gate', () {
    test('nobody signed in', () async {
      final admin = controllerFor(FakeAdminBackend());
      expect(admin.stage, AdminStage.checking);

      await admin.open();

      expect(admin.stage, AdminStage.signedOut);
      expect(admin.session, isNull);
      expect(admin.error, isNull);
    });

    test('an admin gets the dashboard', () async {
      final admin = controllerFor(FakeAdminBackend(account: ownerSession));
      await admin.open();

      await admin.signIn();

      expect(admin.stage, AdminStage.admin);
      expect(admin.session, ownerSession);
    });

    test(
      'an earlier admin session is picked up when the console opens',
      () async {
        final backend = FakeAdminBackend()..signedIn = ownerSession;
        final admin = controllerFor(backend);

        await admin.open();

        expect(admin.stage, AdminStage.admin);
      },
    );

    test(
      'any other account is told it is not an admin, and sees nothing',
      () async {
        final backend = FakeAdminBackend(
          account: guestSession,
          installRecords: [installRecord('a', firstSeen: now)],
        );
        final admin = controllerFor(backend);
        await admin.open();

        await admin.signIn();
        await admin.loadStats();

        expect(admin.stage, AdminStage.notAdmin);
        expect(admin.session, guestSession);
        expect(admin.stats.value, isNull);
      },
    );

    test('Check again lets the account in once access was granted', () async {
      final backend = FakeAdminBackend(account: guestSession);
      final admin = controllerFor(backend);
      await admin.open();
      await admin.signIn();

      await admin.checkAgain();
      expect(admin.stage, AdminStage.notAdmin);

      backend.afterGrant = const AdminSession(
        uid: 'guest-uid',
        email: 'guest@example.test',
        isAdmin: true,
      );
      await admin.checkAgain();

      expect(admin.stage, AdminStage.admin);
    });

    test('backing out of the account picker changes nothing', () async {
      final admin = controllerFor(FakeAdminBackend());
      await admin.open();

      await admin.signIn();

      expect(admin.stage, AdminStage.signedOut);
      expect(admin.error, isNull);
    });

    test('a failed sign-in says why and stays signed out', () async {
      final backend = FakeAdminBackend(account: ownerSession);
      final admin = controllerFor(backend);
      await admin.open();
      backend.failure = const BackendOffline();

      await admin.signIn();

      expect(admin.stage, AdminStage.signedOut);
      expect(admin.error, backendMessage(const BackendOffline()));

      backend.failure = null;
      await admin.signIn();
      expect(admin.stage, AdminStage.admin);
      expect(admin.error, isNull);
    });

    test(
      'opening without a connection lands on sign-in with the reason',
      () async {
        final backend = FakeAdminBackend()..failure = const BackendOffline();
        final admin = controllerFor(backend);

        await admin.open();

        expect(admin.stage, AdminStage.signedOut);
        expect(admin.error, isNotNull);
      },
    );

    test('signing out forgets what was loaded', () async {
      final backend = FakeAdminBackend(
        account: ownerSession,
        installRecords: [installRecord('a', firstSeen: now)],
      );
      final admin = controllerFor(backend);
      await admin.open();
      await admin.signIn();
      await admin.loadStats();
      expect(admin.stats.value, isNotNull);

      await admin.signOut();

      expect(admin.stage, AdminStage.signedOut);
      expect(admin.stats.value, isNull);
      expect(backend.signOuts, 1);
    });

    test('an account that is not an admin can be forgotten', () async {
      final backend = FakeAdminBackend(account: guestSession);
      final admin = controllerFor(backend);
      await admin.open();
      await admin.signIn();

      await admin.forgetAccount();

      expect(backend.forgotten, 1);
      expect(admin.stage, AdminStage.signedOut);
      expect(admin.session, isNull);
    });

    test('the emulator test sign-in passes the typed account on', () async {
      final backend = FakeAdminBackend(
        account: ownerSession,
        offersTestSignIn: true,
      );
      final admin = controllerFor(backend);
      await admin.open();

      await admin.signInForTesting('owner@example.test', 'emulator-only');

      expect(admin.offersTestSignIn, isTrue);
      expect(backend.testSignIn, ('owner@example.test', 'emulator-only'));
      expect(admin.stage, AdminStage.admin);
    });
  });

  group('the dashboard', () {
    Future<(AdminController, FakeAdminBackend)> signedIn({
      FakeAdminBackend? backend,
    }) async {
      final fake = backend ?? FakeAdminBackend();
      fake.account = ownerSession;
      final admin = controllerFor(fake);
      await admin.open();
      await admin.signIn();
      return (admin, fake);
    }

    test('the overview is computed from the install records', () async {
      final (admin, _) = await signedIn(
        backend: FakeAdminBackend(
          installRecords: [
            installRecord('a', firstSeen: now),
            installRecord(
              'b',
              firstSeen: now.subtract(const Duration(days: 10)),
              lang: 'hi',
            ),
          ],
        ),
      );

      await admin.loadStats();

      final stats = admin.stats.value!;
      expect(stats.total, 2);
      expect(stats.newToday, 1);
      expect(stats.activeMonth, 2);
      expect(admin.stats.loading, isFalse);
      expect(admin.stats.error, isNull);
    });

    test('a failed refresh keeps the numbers and says why', () async {
      final (admin, backend) = await signedIn(
        backend: FakeAdminBackend(
          installRecords: [installRecord('a', firstSeen: now)],
        ),
      );
      await admin.loadStats();
      backend.failure = const BackendOffline();

      await admin.loadStats();

      expect(admin.stats.value!.total, 1);
      expect(admin.stats.error, backendMessage(const BackendOffline()));
      expect(admin.stage, AdminStage.admin);
    });

    test('a refusal closes the dashboard: access was taken away', () async {
      final (admin, backend) = await signedIn();
      backend.signedIn = guestSession;

      await admin.loadFeedback();

      expect(admin.stage, AdminStage.notAdmin);
      expect(admin.session!.isAdmin, isFalse);
      expect(admin.feedback.error, backendMessage(const BackendDenied()));
    });

    test(
      'feedback can be marked done with a note, reopened and deleted',
      () async {
        final (admin, backend) = await signedIn(
          backend: FakeAdminBackend(
            feedbackItems: [feedbackItem('one'), feedbackItem('two')],
          ),
        );
        await admin.loadFeedback();
        final one = admin.feedback.value!.first;

        expect(
          await admin.updateFeedback(one, done: true, note: 'Fixed in 1.4.2'),
          isNull,
        );
        expect(admin.feedback.value!.first.done, isTrue);
        expect(admin.feedback.value!.first.note, 'Fixed in 1.4.2');
        expect(backend.feedbackItems.first.done, isTrue);

        expect(
          await admin.updateFeedback(
            admin.feedback.value!.first,
            done: false,
            note: 'Fixed in 1.4.2',
          ),
          isNull,
        );
        expect(backend.feedbackItems.first.done, isFalse);

        expect(await admin.deleteFeedback(admin.feedback.value!.first), isNull);
        expect(admin.feedback.value!.map((item) => item.id), ['two']);
        expect(backend.feedbackItems.map((item) => item.id), ['two']);
      },
    );

    test(
      'a failed change leaves the list as it was and returns the reason',
      () async {
        final (admin, backend) = await signedIn(
          backend: FakeAdminBackend(feedbackItems: [feedbackItem('one')]),
        );
        await admin.loadFeedback();
        backend.failure = const BackendOffline();

        final problem = await admin.updateFeedback(
          admin.feedback.value!.single,
          done: true,
          note: '',
        );

        expect(problem, backendMessage(const BackendOffline()));
        expect(admin.feedback.value!.single.done, isFalse);
        expect(
          await admin.deleteFeedback(admin.feedback.value!.single),
          isNotNull,
        );
        expect(admin.feedback.value, hasLength(1));
      },
    );

    test('remote settings are loaded and published', () async {
      final (admin, backend) = await signedIn(
        backend: FakeAdminBackend(
          remote: const RemoteSettings(latestBuild: 10),
        ),
      );
      await admin.loadSettings();
      expect(admin.settings.value, const RemoteSettings(latestBuild: 10));

      const next = RemoteSettings(
        minBuild: 9,
        latestBuild: 11,
        notice: Notice(id: 'n1', title: 'Hello'),
      );
      expect(await admin.saveSettings(next), isNull);

      expect(backend.saved, [next]);
      expect(admin.settings.value, next);
    });

    test('a failed publish keeps the old settings', () async {
      final (admin, backend) = await signedIn(
        backend: FakeAdminBackend(
          remote: const RemoteSettings(latestBuild: 10),
        ),
      );
      await admin.loadSettings();
      backend.failure = const BackendFailed();

      final problem = await admin.saveSettings(
        const RemoteSettings(minBuild: 10, latestBuild: 10),
      );

      expect(problem, backendMessage(const BackendFailed()));
      expect(admin.settings.value, const RemoteSettings(latestBuild: 10));
      expect(backend.saved, isEmpty);
    });
  });

  test('every failure has words for the owner', () {
    for (final error in const <BackendException>[
      BackendUnavailable(),
      BackendOffline(),
      BackendDenied(),
      BackendFailed(),
    ]) {
      expect(backendMessage(error), isNotEmpty);
    }
  });
}
