import 'package:agecalculator/app.dart';
import 'package:agecalculator/models/app_info.dart';
import 'package:agecalculator/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_driver.dart';
import 'fake_backend.dart';
import 'upcoming_fixtures.dart';

const testAppInfo = AppInfo(version: '1.4.1', build: 10);
const versionLine = 'Version 1.4.1 (10)';

/// Launches the real app with a fake backend (or none when both fakes are
/// null), a fixed clock and a known version, in en_US.
///
/// Links the app tries to open land in [opened] instead of a browser.
Future<void> launchWithBackend(
  WidgetTester tester, {
  FakeAppBackend? app,
  FakeAdminBackend? admin,
  Map<String, Object> preferences = const {},
  Size size = const Size(412, 915),
  List<Uri>? opened,
  bool canOpenLinks = true,
}) async {
  tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  setSurfaceSize(tester, size);
  SharedPreferences.setMockInitialValues(preferences);
  await tester.pumpWidget(
    AgeCalculatorApp(
      clock: fixedNow,
      appInfo: testAppInfo,
      backends: app == null && admin == null
          ? null
          : (app: app ?? FakeAppBackend(), admin: admin ?? FakeAdminBackend()),
      openLink: (link) async {
        opened?.add(link);
        return canOpenLinks;
      },
    ),
  );
  await tester.pumpAndSettle();
}

/// Closes the app and starts it again with [app] over the same stored
/// preferences.
Future<void> relaunchWithSamePreferences(
  WidgetTester tester,
  FakeAppBackend app,
) async {
  await tester.pumpWidget(const SizedBox());
  SharedPreferences.resetStatic();
  await tester.pumpWidget(
    AgeCalculatorApp(
      clock: fixedNow,
      appInfo: testAppInfo,
      backends: (app: app, admin: FakeAdminBackend()),
      openLink: (_) async => true,
    ),
  );
  await tester.pumpAndSettle();
}

/// Scrolls the Settings tab until [finder] is on screen.
Future<void> revealInSettings(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    120,
    scrollable: find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

/// Taps the version line at the bottom of Settings [times] times.
Future<void> tapVersionLine(WidgetTester tester, {int times = 7}) async {
  await revealInSettings(tester, find.text(versionLine));
  for (var i = 0; i < times; i++) {
    await tester.tap(find.text(versionLine));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}
