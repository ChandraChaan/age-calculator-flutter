import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/screens/admin/admin_screen.dart';
import 'package:agecalculator/screens/admin/admin_settings_tab.dart';
import 'package:agecalculator/services/app_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/app_launcher.dart';
import 'support/backend_launcher.dart';
import 'support/fake_backend.dart';
import 'support/upcoming_fixtures.dart';

DateTime _daysAgo(int days) =>
    fixedNow().toUtc().subtract(Duration(days: days));

FakeAdminBackend _backendWithData() => FakeAdminBackend(
  account: ownerSession,
  installRecords: [
    installRecord('a', firstSeen: _daysAgo(0)),
    installRecord('b', firstSeen: _daysAgo(2), lang: 'hi'),
    installRecord('c', firstSeen: _daysAgo(9), lastSeen: _daysAgo(1)),
    installRecord(
      'd',
      firstSeen: _daysAgo(20),
      lastSeen: _daysAgo(3),
      version: '1.4.0',
      build: 9,
    ),
    installRecord(
      'e',
      firstSeen: _daysAgo(80),
      lastSeen: _daysAgo(50),
      version: '1.3.1',
      build: 7,
      lang: 'ta',
    ),
  ],
  feedbackItems: [
    feedbackItem('one', text: 'Please add a yearly summary.'),
    feedbackItem('two', text: 'The widget is a day behind.'),
    feedbackItem('three', text: 'Lovely app.', done: true, note: 'Thanks'),
  ],
  remote: const RemoteSettings(latestBuild: 10),
);

/// Opens the console from Settings, the way the owner does.
Future<void> _openConsole(
  WidgetTester tester, {
  FakeAdminBackend? admin,
  bool withBackend = true,
}) async {
  await launchWithBackend(
    tester,
    app: withBackend ? FakeAppBackend() : null,
    admin: withBackend ? admin ?? FakeAdminBackend() : null,
    preferences: {'flutter.backend_share_stats': false},
  );
  await openTab(tester, 'Settings');
  await tapVersionLine(tester);
}

/// Scrolls the console page until [finder] is on screen.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    120,
    scrollable: find
        .descendant(
          of: find.byType(AdminScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> _signIn(WidgetTester tester) async {
  await _reveal(tester, find.text('Sign in with Google'));
  await tester.tap(find.text('Sign in with Google'));
  await tester.pumpAndSettle();
}

Future<void> _openConsoleTab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(Tab, label));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextField, label);

void main() {
  group('the way in', () {
    testWidgets('six taps on the version do nothing; the seventh opens the '
        'console', (tester) async {
      await launchWithBackend(tester, app: FakeAppBackend());
      await openTab(tester, 'Settings');

      await tapVersionLine(tester, times: 6);
      expect(find.byType(AdminScreen), findsNothing);

      await tapVersionLine(tester, times: 1);
      expect(find.byType(AdminScreen), findsOneWidget);
      expect(find.text('Owner sign-in'), findsOneWidget);
    });

    testWidgets('slow taps do not add up', (tester) async {
      await launchWithBackend(tester, app: FakeAppBackend());
      await openTab(tester, 'Settings');
      await revealInSettings(tester, find.text(versionLine));

      for (var i = 0; i < 9; i++) {
        await tester.tap(find.text(versionLine));
        // Real time has to pass between taps for them to count as slow.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2100)),
        );
        await tester.pump();
        if (i == 1) break;
      }
      await tapVersionLine(tester, times: 5);

      expect(find.byType(AdminScreen), findsNothing);
    });

    testWidgets('a build without a backend says so and offers no sign-in', (
      tester,
    ) async {
      await _openConsole(tester, withBackend: false);

      expect(find.byType(AdminScreen), findsOneWidget);
      expect(find.text('No backend in this build'), findsOneWidget);
      expect(find.text('Sign in with Google'), findsNothing);
    });
  });

  group('the gate', () {
    testWidgets('an account without admin access sees nothing but its id', (
      tester,
    ) async {
      final admin = _backendWithData()..account = guestSession;
      await _openConsole(tester, admin: admin);

      await _signIn(tester);

      expect(find.text('Not an admin'), findsOneWidget);
      expect(find.text('guest-uid'), findsOneWidget);
      expect(find.text('guest@example.test'), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
      expect(find.text('Please add a yearly summary.'), findsNothing);
    });

    testWidgets('Check again opens the dashboard once access is granted', (
      tester,
    ) async {
      final admin = _backendWithData()..account = guestSession;
      await _openConsole(tester, admin: admin);
      await _signIn(tester);

      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(find.text('Not an admin'), findsOneWidget);

      admin.afterGrant = const AdminSession(
        uid: 'guest-uid',
        email: 'guest@example.test',
        isAdmin: true,
      );
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();

      expect(find.text('Not an admin'), findsNothing);
      expect(find.byType(TabBar), findsOneWidget);
    });

    testWidgets('leaving the page forgets the account', (tester) async {
      final admin = _backendWithData()..account = guestSession;
      await _openConsole(tester, admin: admin);
      await _signIn(tester);

      await tester.tap(find.text('Sign out and forget this account'));
      await tester.pumpAndSettle();

      expect(admin.forgotten, 1);
      expect(find.text('Owner sign-in'), findsOneWidget);
    });

    testWidgets('a failed sign-in says why', (tester) async {
      final admin = _backendWithData();
      await _openConsole(tester, admin: admin);
      admin.failure = const BackendOffline();

      await _signIn(tester);

      expect(
        find.text('No connection. Check the internet and try again.'),
        findsOneWidget,
      );
      expect(find.byType(TabBar), findsNothing);
    });

    testWidgets('the emulator test sign-in is not offered in a normal build', (
      tester,
    ) async {
      await _openConsole(tester, admin: _backendWithData());

      expect(find.text('Emulator test account'), findsNothing);
    });

    testWidgets('with the emulators, a test account signs in by email', (
      tester,
    ) async {
      final admin = _backendWithData()..offersTestSignIn = true;
      await _openConsole(tester, admin: admin);

      await tester.enterText(_field('Test email'), ' owner@example.test ');
      await tester.enterText(_field('Test password'), 'emulator-only');
      await tester.ensureVisible(find.text('Sign in to the emulator'));
      await tester.tap(find.text('Sign in to the emulator'));
      await tester.pumpAndSettle();

      expect(admin.testSignIn, ('owner@example.test', 'emulator-only'));
      expect(find.byType(TabBar), findsOneWidget);
    });
  });

  group('the dashboard', () {
    Future<FakeAdminBackend> openDashboard(WidgetTester tester) async {
      final admin = _backendWithData();
      await _openConsole(tester, admin: admin);
      await _signIn(tester);
      return admin;
    }

    testWidgets('Overview counts installs, active installs and the splits', (
      tester,
    ) async {
      await openDashboard(tester);

      // 5 counted; 1 new today; 3 new in 7 days... shown as number tiles.
      expect(find.text('Counted'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('New today'), findsOneWidget);
      expect(find.text('1.4.1 (10)'), findsOneWidget);
      // 3 of the 4 active installs: once for the version, once for English.
      expect(find.text('3 · 75%'), findsNWidgets(2));
      expect(find.text('1.4.0 (9)'), findsOneWidget);
      // Not seen for 50 days: counted, but in no split.
      expect(find.text('1.3.1 (7)'), findsNothing);
      await _reveal(tester, find.text('hi'));
      expect(find.text('hi'), findsOneWidget);
      expect(find.text('ta'), findsNothing);
    });

    testWidgets('Overview with nobody counted explains why', (tester) async {
      final admin = FakeAdminBackend(account: ownerSession);
      await _openConsole(tester, admin: admin);
      await _signIn(tester);

      expect(find.textContaining('No installs have reported yet'), findsOne);
    });

    testWidgets('Feedback shows what is open; done items are a tap away', (
      tester,
    ) async {
      await openDashboard(tester);
      await _openConsoleTab(tester, 'Feedback');

      expect(find.text('Open (2)'), findsOneWidget);
      expect(find.text('Please add a yearly summary.'), findsOneWidget);
      expect(find.text('The widget is a day behind.'), findsOneWidget);
      expect(find.text('Lovely app.'), findsNothing);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Lovely app.'), findsOneWidget);
      expect(find.text('Note: Thanks'), findsOneWidget);
      expect(find.text('Please add a yearly summary.'), findsNothing);
    });

    testWidgets('a note is marked done, given a private note and deleted', (
      tester,
    ) async {
      final admin = await openDashboard(tester);
      await _openConsoleTab(tester, 'Feedback');

      await tester.tap(find.text('Add note').first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        ' Planned for 1.5 ',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(admin.feedbackItems.first.note, 'Planned for 1.5');
      expect(find.text('Note: Planned for 1.5'), findsOneWidget);

      await tester.tap(find.text('Mark done').first);
      await tester.pumpAndSettle();
      expect(admin.feedbackItems.first.done, isTrue);
      expect(find.text('Open (1)'), findsOneWidget);
      expect(find.text('Please add a yearly summary.'), findsNothing);

      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this feedback?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(admin.feedbackItems.map((item) => item.id), ['one', 'three']);
      expect(find.text('Nothing waiting.'), findsOneWidget);
    });

    testWidgets('a change that fails says why and changes nothing', (
      tester,
    ) async {
      final admin = await openDashboard(tester);
      await _openConsoleTab(tester, 'Feedback');
      admin.failure = const BackendOffline();

      await tester.tap(find.text('Mark done').first);
      await tester.pumpAndSettle();

      expect(
        find.text('No connection. Check the internet and try again.'),
        findsOneWidget,
      );
      expect(find.text('Open (2)'), findsOneWidget);
    });

    testWidgets('App publishes the newest build and an announcement', (
      tester,
    ) async {
      final admin = await openDashboard(tester);
      await _openConsoleTab(tester, 'App');

      expect(find.textContaining('This phone runs build 10'), findsOneWidget);
      await tester.enterText(_field('Newest build on Google Play'), '11');
      await tester.tap(find.text('Announcement'));
      await tester.pumpAndSettle();
      await tester.enterText(_field('Title'), 'Version 1.5 is out');
      await tester.enterText(_field('Message'), 'With yearly summaries.');
      await tester.enterText(
        _field('Link (optional, https://)'),
        'https://chandrachaan.com/',
      );
      await tester.ensureVisible(find.text('Publish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();

      final saved = admin.saved.single;
      expect(saved.minBuild, 0);
      expect(saved.latestBuild, 11);
      expect(saved.notice!.title, 'Version 1.5 is out');
      expect(saved.notice!.body, 'With yearly summaries.');
      expect(saved.notice!.link, 'https://chandrachaan.com/');
      expect(saved.notice!.id, isNotEmpty);
      expect(find.text('Published'), findsOneWidget);
    });

    testWidgets('an announcement needs a title and an https link', (
      tester,
    ) async {
      final admin = await openDashboard(tester);
      await _openConsoleTab(tester, 'App');
      await tester.tap(find.text('Announcement'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Publish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      expect(find.text('The announcement needs a title.'), findsOneWidget);

      await tester.enterText(_field('Title'), 'Hello');
      await tester.enterText(
        _field('Link (optional, https://)'),
        'http://example.com',
      );
      await tester.ensureVisible(find.text('Publish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();

      expect(find.text('The link must start with https://'), findsOneWidget);
      expect(admin.saved, isEmpty);
    });

    testWidgets('requiring a build shows who it stops and asks first', (
      tester,
    ) async {
      final admin = await openDashboard(tester);
      await _openConsoleTab(tester, 'App');

      await tester.enterText(_field('Oldest build allowed'), '11');
      await tester.pumpAndSettle();
      // 4 installs were active in the last 30 days, all older than 11.
      expect(
        find.text('4 of 4 counted active installs would have to update.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Publish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();

      expect(find.text('Require build 11?'), findsOneWidget);
      expect(find.textContaining('That includes this phone'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(admin.saved, isEmpty);

      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Require it'));
      await tester.pumpAndSettle();

      // The newest build can never be older than the oldest allowed one.
      expect(
        admin.saved.single,
        const RemoteSettings(minBuild: 11, latestBuild: 11),
      );
    });

    testWidgets('losing admin access closes the dashboard', (tester) async {
      final admin = await openDashboard(tester);
      admin.signedIn = guestSession;

      await _openConsoleTab(tester, 'Feedback');

      expect(find.text('Not an admin'), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
    });

    testWidgets('Sign out returns to the sign-in page', (tester) async {
      final admin = await openDashboard(tester);

      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();

      expect(admin.signOuts, 1);
      expect(find.text('Owner sign-in'), findsOneWidget);
    });
  });

  group('small screen, large text', () {
    testWidgets('every page of the console fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final admin = _backendWithData()..account = guestSession;
      await launchWithBackend(
        tester,
        app: FakeAppBackend(),
        admin: admin,
        preferences: {'flutter.backend_share_stats': false},
        size: const Size(320, 568),
      );
      await openTab(tester, 'Settings');
      await tapVersionLine(tester);
      expect(find.text('Owner sign-in'), findsOneWidget);

      await _signIn(tester);
      expect(find.text('Not an admin'), findsOneWidget);

      admin.afterGrant = ownerSession;
      await _reveal(tester, find.text('Check again'));
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(find.byType(TabBar), findsOneWidget);

      await _openConsoleTab(tester, 'Feedback');
      expect(find.text('Please add a yearly summary.'), findsOneWidget);
      await _openConsoleTab(tester, 'App');
      final appTab = find
          .descendant(
            of: find.byType(AdminSettingsTab),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Announcement'),
        120,
        scrollable: appTab,
      );
      await tester.ensureVisible(find.text('Announcement'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Announcement'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(_field('Title'), 120, scrollable: appTab);
      await tester.scrollUntilVisible(
        find.text('Publish'),
        120,
        scrollable: appTab,
      );
      expect(find.text('Publish'), findsOneWidget);
    });
  });
}
