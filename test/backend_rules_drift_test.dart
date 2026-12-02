import 'dart:io';

import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/models/remote_settings.dart';
import 'package:flutter_test/flutter_test.dart';

/// The security rules are tested against the emulator in tools/admin
/// (`npm run test:rules`). These checks only catch the app and the rules
/// drifting apart: a limit or field changed on one side and not the other.
void main() {
  final rules = File('firestore.rules').readAsStringSync();

  test('an install record holds exactly five fields', () {
    const fields = "['firstSeen', 'lastSeen', 'lang', 'v', 'build']";

    expect(rules, contains('d.keys().hasOnly($fields)'));
    expect(rules, contains('d.keys().hasAll($fields)'));

    final backend = File(
      'lib/services/firebase_backend.dart',
    ).readAsStringSync();
    final report = backend.substring(
      backend.indexOf('Future<void> reportInstall'),
      backend.indexOf('Future<void> sendFeedback'),
    );
    final written = RegExp(r"'(\w+)':").allMatches(report).map((m) => m[1]);
    expect(written.toSet(), {'firstSeen', 'lastSeen', 'lang', 'v', 'build'});
  });

  test('feedback kinds and limits match', () {
    final kinds = FeedbackKind.values.map((kind) => "'${kind.name}'");

    expect(rules, contains('kind in [${kinds.join(', ')}]'));
    expect(rules, contains('text.size() <= ${FeedbackDraft.maxLength}'));
    expect(rules, contains("get('note', ''), ${FeedbackItem.maxNote})"));
  });

  test('announcement limits match', () {
    expect(rules, contains('shortString(n.id, ${Notice.maxId})'));
    expect(rules, contains('shortString(n.title, ${Notice.maxTitle})'));
    expect(rules, contains('shortString(n.body, ${Notice.maxBody})'));
    expect(rules, contains('shortString(n.link, ${Notice.maxLink})'));
    expect(rules, contains("n.link.matches('https://.+')"));
  });

  test('admin access is the claim or the allow-list, and nothing else is '
      'open', () {
    expect(rules, contains("request.auth.token.get('admin', false) == true"));
    expect(
      rules,
      contains(
        r'exists(/databases/$(database)/documents/admins/$(request.auth.uid))',
      ),
    );
    expect(
      rules,
      contains(
        'match /admins/{uid} {\n'
        '      allow read: if signedIn() && request.auth.uid == uid;\n'
        '      allow write: if false;',
      ),
    );
    expect(
      rules,
      contains('match /{document=**} {\n      allow read, write: if false;'),
    );
  });

  test('nothing in the backend code can reach events, contacts or '
      'calendars', () {
    const backendFiles = [
      'lib/services/app_backend.dart',
      'lib/services/backend_config.dart',
      'lib/services/firebase_backend.dart',
      'lib/state/backend_controller.dart',
      'lib/state/admin_controller.dart',
      'lib/models/install_record.dart',
      'lib/models/feedback.dart',
      'lib/models/remote_settings.dart',
      'lib/engine/admin_stats.dart',
    ];
    const onDeviceOnly = [
      'models/event.dart',
      'models/age_result.dart',
      'data/event_storage.dart',
      'data/event_codec.dart',
      'state/event_controller.dart',
      'services/device_import.dart',
      'services/age_service.dart',
      'services/reminder_service.dart',
      'home_widget/',
    ];

    for (final path in backendFiles) {
      final source = File(path).readAsStringSync();
      final imports = RegExp(
        r'''^import\s+['"]([^'"]+)['"]''',
        multiLine: true,
      ).allMatches(source).map((match) => match[1]!);
      for (final import in imports) {
        for (final forbidden in onDeviceOnly) {
          expect(
            import.contains(forbidden),
            isFalse,
            reason: '$path imports $import',
          );
        }
      }
    }
  });
}
