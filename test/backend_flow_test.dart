import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/models/install_record.dart';
import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/screens/app_shell.dart';
import 'package:agecalculator/screens/feedback_screen.dart';
import 'package:agecalculator/screens/update_required_screen.dart';
import 'package:agecalculator/services/app_backend.dart';
import 'package:agecalculator/services/link_opener.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/app_launcher.dart';
import 'support/backend_launcher.dart';
import 'support/fake_backend.dart';

const _question = 'Share anonymous statistics?';
const _section = 'Feedback and statistics';
const _report = InstallReport(version: '1.4.1', build: 10, lang: 'en');

Switch _statsSwitch(WidgetTester tester) => tester.widget<Switch>(
  find.descendant(
    of: find.widgetWithText(SwitchListTile, 'Share anonymous statistics'),
    matching: find.byType(Switch),
  ),
);

void main() {
  group('a build without a backend', () {
    testWidgets('asks nothing, offers no feedback and sends nothing', (
      tester,
    ) async {
      await launchWithBackend(tester);

      expect(find.text(_question), findsNothing);
      await openTab(tester, 'Upcoming');
      expect(find.text(_question), findsNothing);

      await openTab(tester, 'Settings');
      await revealInSettings(tester, find.text(versionLine));
      expect(find.text(_section), findsNothing);
      expect(find.text('Send feedback'), findsNothing);
      expect(find.text('Share anonymous statistics'), findsNothing);
      expect(find.text('Delete my statistics'), findsNothing);
      expect(find.byType(UpdateRequiredScreen), findsNothing);

      final keys = await storedKeys();
      expect(keys.where((key) => key.startsWith('backend_')), isEmpty);
    });
  });

  group('the statistics question', () {
    testWidgets('is asked on both main tabs, and nothing is sent meanwhile', (
      tester,
    ) async {
      final app = FakeAppBackend();
      await launchWithBackend(tester, app: app);

      await openTab(tester, 'Upcoming');
      expect(find.text(_question), findsOneWidget);
      await openTab(tester, 'Age');
      expect(find.text(_question), findsOneWidget);
      expect(app.reports, isEmpty);
    });

    testWidgets('Yes reports this install once and closes the question', (
      tester,
    ) async {
      final app = FakeAppBackend();
      await launchWithBackend(tester, app: app);

      await tester.tap(find.text('Yes, share'));
      await tester.pumpAndSettle();

      expect(app.reports, [_report]);
      expect(find.text(_question), findsNothing);
      await openTab(tester, 'Upcoming');
      expect(find.text(_question), findsNothing);
    });

    testWidgets('No thanks sends nothing and is remembered', (tester) async {
      final app = FakeAppBackend();
      await launchWithBackend(tester, app: app);

      await tester.tap(find.text('No thanks'));
      await tester.pumpAndSettle();

      expect(find.text(_question), findsNothing);
      expect(app.reports, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('backend_share_stats'), isFalse);
    });

    testWidgets('only the version, build and language are ever reported, '
        'whatever the user has saved', (tester) async {
      final app = FakeAppBackend();
      await launchWithBackend(tester, app: app);
      await tester.tap(find.text('Yes, share'));
      await tester.pumpAndSettle();

      // The whole of what left the phone.
      expect(app.reports.single.toString(), 'InstallReport(1.4.1+10, en)');
      expect(app.feedback, isEmpty);
    });
  });

  group('Settings with a backend', () {
    testWidgets('the switch shows and changes the choice', (tester) async {
      final app = FakeAppBackend();
      await launchWithBackend(tester, app: app);
      await openTab(tester, 'Settings');
      await revealInSettings(tester, find.text('Delete my statistics'));

      expect(find.text(_section), findsOneWidget);
      expect(_statsSwitch(tester).value, isFalse);

      await tester.tap(find.text('Share anonymous statistics'));
      await tester.pumpAndSettle();
      expect(_statsSwitch(tester).value, isTrue);
      expect(app.reports, [_report]);

      await tester.tap(find.text('Share anonymous statistics'));
      await tester.pumpAndSettle();
      expect(_statsSwitch(tester).value, isFalse);
      expect(app.reports, hasLength(1));

      // Answered in Settings: the question is not asked any more.
      await openTab(tester, 'Age');
      expect(find.text(_question), findsNothing);
    });

    testWidgets('Delete my statistics asks first, then deletes and turns '
        'sharing off', (tester) async {
      final app = FakeAppBackend();
      await launchWithBackend(
        tester,
        app: app,
        preferences: {'flutter.backend_share_stats': true},
      );
      await openTab(tester, 'Settings');
      await revealInSettings(tester, find.text('Delete my statistics'));
      expect(_statsSwitch(tester).value, isTrue);

      await tester.tap(find.text('Delete my statistics'));
      await tester.pumpAndSettle();
      expect(find.text('Delete my statistics?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(app.deletions, 0);
      expect(_statsSwitch(tester).value, isTrue);

      await tester.tap(find.text('Delete my statistics'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(app.deletions, 1);
      expect(find.text('Your statistics were deleted'), findsOneWidget);
      expect(_statsSwitch(tester).value, isFalse);
    });

    testWidgets('without a connection the deletion says so, and sharing is '
        'still off', (tester) async {
      final app = FakeAppBackend();
      await launchWithBackend(
        tester,
        app: app,
        preferences: {'flutter.backend_share_stats': true},
      );
      app.failure = const BackendOffline();
      await openTab(tester, 'Settings');
      await revealInSettings(tester, find.text('Delete my statistics'));

      await tester.tap(find.text('Delete my statistics'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(
        find.text('Sharing is off. Connect to the internet to delete.'),
        findsOneWidget,
      );
      expect(_statsSwitch(tester).value, isFalse);
    });
  });

  group('feedback', () {
    Future<FakeAppBackend> openFeedback(WidgetTester tester) async {
      final app = FakeAppBackend();
      await launchWithBackend(tester, app: app);
      await openTab(tester, 'Settings');
      await revealInSettings(tester, find.text('Send feedback'));
      await tester.tap(find.text('Send feedback'));
      await tester.pumpAndSettle();
      return app;
    }

    FilledButton sendButton(WidgetTester tester) => tester.widget<FilledButton>(
      find.ancestor(of: find.text('Send'), matching: find.byType(FilledButton)),
    );

    testWidgets('sends what was typed, with its kind, and returns', (
      tester,
    ) async {
      final app = await openFeedback(tester);
      expect(sendButton(tester).onPressed, isNull);

      await tester.tap(find.text('Problem'));
      await tester.enterText(find.byType(TextField), '  The widget is late ');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();

      final (draft, from) = app.feedback.single;
      expect(draft.kind, FeedbackKind.problem);
      expect(draft.cleanText, 'The widget is late');
      expect(from, _report);
      expect(find.byType(FeedbackScreen), findsNothing);
      expect(find.text('Thanks! Your feedback was sent.'), findsOneWidget);
      // Sending feedback is not agreeing to statistics.
      expect(app.reports, isEmpty);
    });

    testWidgets('says what is sent before anything is', (tester) async {
      await openFeedback(tester);

      expect(
        find.textContaining('Your events and dates are never sent'),
        findsOneWidget,
      );
    });

    testWidgets('a failure keeps the text so it can be sent again', (
      tester,
    ) async {
      final app = await openFeedback(tester);
      app.failure = const BackendOffline();
      await tester.enterText(find.byType(TextField), 'More themes');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();

      expect(find.byType(FeedbackScreen), findsOneWidget);
      expect(find.text('More themes'), findsOneWidget);
      expect(
        find.text('No connection. Check the internet and try again.'),
        findsOneWidget,
      );

      app.failure = null;
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(app.feedback, hasLength(1));
    });
  });

  group('the owner’s announcement', () {
    const notice = Notice(
      id: 'n1',
      title: 'Widgets are here',
      body: 'Add Age Calculator to your home screen.',
      link: 'https://chandrachaan.com/',
    );

    testWidgets('shows on the main tabs and opens its link', (tester) async {
      final opened = <Uri>[];
      await launchWithBackend(
        tester,
        app: FakeAppBackend(settings: const RemoteSettings(notice: notice)),
        opened: opened,
      );

      expect(find.text('Widgets are here'), findsOneWidget);
      expect(
        find.text('Add Age Calculator to your home screen.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(opened, [Uri.parse('https://chandrachaan.com/')]);
    });

    testWidgets('Close hides it for good; a new one shows again', (
      tester,
    ) async {
      final app = FakeAppBackend(
        settings: const RemoteSettings(notice: notice),
      );
      await launchWithBackend(tester, app: app);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Widgets are here'), findsNothing);

      await relaunchWithSamePreferences(tester, app);
      expect(find.text('Widgets are here'), findsNothing);

      app.settings = const RemoteSettings(
        notice: Notice(id: 'n2', title: 'Version 1.5 is out'),
      );
      await relaunchWithSamePreferences(tester, app);
      expect(find.text('Version 1.5 is out'), findsOneWidget);
      // No link, so nothing to open.
      expect(find.text('Open'), findsNothing);
    });

    testWidgets('a link that cannot be opened says so', (tester) async {
      await launchWithBackend(
        tester,
        app: FakeAppBackend(settings: const RemoteSettings(notice: notice)),
        canOpenLinks: false,
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text("Couldn't open the link."), findsOneWidget);
    });
  });

  group('updates', () {
    testWidgets('a newer build on Google Play is offered, not forced', (
      tester,
    ) async {
      final opened = <Uri>[];
      await launchWithBackend(
        tester,
        app: FakeAppBackend(settings: const RemoteSettings(latestBuild: 11)),
        opened: opened,
      );

      expect(find.text('Update available'), findsOneWidget);
      expect(find.byType(UpdateRequiredScreen), findsNothing);
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();

      expect(opened, [playStoreLink]);
      expect(find.byType(AppShell), findsOneWidget);
    });

    testWidgets('the current build is offered nothing', (tester) async {
      await launchWithBackend(
        tester,
        app: FakeAppBackend(
          settings: const RemoteSettings(minBuild: 10, latestBuild: 10),
        ),
      );

      expect(find.text('Update available'), findsNothing);
      expect(find.byType(UpdateRequiredScreen), findsNothing);
    });

    testWidgets('a build the owner no longer allows must update', (
      tester,
    ) async {
      final opened = <Uri>[];
      await launchWithBackend(
        tester,
        app: FakeAppBackend(
          settings: const RemoteSettings(minBuild: 11, latestBuild: 11),
        ),
        opened: opened,
      );

      expect(find.byType(UpdateRequiredScreen), findsOneWidget);
      expect(find.text('Update needed'), findsOneWidget);
      // The app is still there underneath, but out of reach.
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(AppShell, skipOffstage: false), findsOneWidget);

      await tester.tap(find.text('Update on Google Play'));
      await tester.pumpAndSettle();
      expect(opened, [playStoreLink]);
    });

    testWidgets('the requirement holds offline on the next launch, and lifts '
        'when the owner lifts it', (tester) async {
      final app = FakeAppBackend(
        settings: const RemoteSettings(minBuild: 11, latestBuild: 11),
      );
      await launchWithBackend(tester, app: app);
      expect(find.byType(UpdateRequiredScreen), findsOneWidget);

      app.failure = const BackendOffline();
      await relaunchWithSamePreferences(tester, app);
      expect(find.byType(UpdateRequiredScreen), findsOneWidget);

      app
        ..failure = null
        ..settings = const RemoteSettings(latestBuild: 10);
      await relaunchWithSamePreferences(tester, app);
      expect(find.byType(UpdateRequiredScreen), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });

  group('small screen, large text', () {
    testWidgets('the cards and the Settings section fit', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await launchWithBackend(
        tester,
        app: FakeAppBackend(
          settings: const RemoteSettings(
            latestBuild: 11,
            notice: Notice(
              id: 'n1',
              title: 'A fairly long announcement title for a narrow phone',
              body: 'With a body that also runs over a couple of lines.',
              link: 'https://chandrachaan.com/',
            ),
          ),
        ),
        size: const Size(320, 568),
      );

      await openTab(tester, 'Upcoming');
      expect(find.text('Update available'), findsOneWidget);
      await openTab(tester, 'Age');
      expect(find.text('Update available'), findsOneWidget);

      await openTab(tester, 'Settings');
      await revealInSettings(tester, find.text('Delete my statistics'));
      await revealInSettings(tester, find.text('Send feedback'));
      await tester.tap(find.text('Send feedback'));
      await tester.pumpAndSettle();
      expect(find.byType(FeedbackScreen), findsOneWidget);
    });

    testWidgets('the update request fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await launchWithBackend(
        tester,
        app: FakeAppBackend(
          settings: const RemoteSettings(minBuild: 11, latestBuild: 11),
        ),
        size: const Size(320, 568),
      );

      expect(find.text('Update needed'), findsOneWidget);
    });
  });
}
