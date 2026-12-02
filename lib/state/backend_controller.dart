import 'dart:async';

import 'package:agecalculator/models/app_info.dart';
import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/models/install_record.dart';
import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/services/app_backend.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app's side of the optional backend: the owner's remote settings
/// (forced update, announcement), the anonymous install record and
/// feedback.
///
/// Only created in a build made with Firebase values; without them the app
/// has no instance of this class and behaves as it always did. Network
/// failures never surface on their own: the app keeps working from what it
/// last knew.
class BackendController extends ChangeNotifier {
  BackendController({
    required AppBackend backend,
    required SharedPreferences prefs,
    required this.info,
    required String Function() language,
    DateTime Function() clock = DateTime.now,
    this.statsDefaultOn = false,
  }) : _backend = backend,
       _prefs = prefs,
       _language = language,
       _clock = clock {
    _shareStats = prefs.getBool(_shareKey);
    _settings = RemoteSettings.decode(prefs.getString(_settingsKey));
    _dismissedNotice = prefs.getString(_dismissedKey);
  }

  static const _shareKey = 'backend_share_stats';
  static const _reportDayKey = 'backend_last_report_day';
  static const _settingsKey = 'backend_settings';
  static const _dismissedKey = 'backend_dismissed_notice';

  /// How long the settings fetched in this run are trusted before a
  /// return to the app asks again.
  static const settingsMaxAge = Duration(hours: 3);

  final AppBackend _backend;
  final SharedPreferences _prefs;
  final String Function() _language;
  final DateTime Function() _clock;

  /// The running build.
  final AppInfo info;

  /// Whether an install that has not answered the statistics question is
  /// counted anyway (see `BackendConfig.statsDefaultOn`).
  final bool statsDefaultOn;

  bool? _shareStats;
  RemoteSettings _settings = RemoteSettings.none;
  String? _dismissedNotice;
  bool _started = false;
  bool _disposed = false;
  DateTime? _settingsAskedAt;

  /// The user's answer to "share anonymous statistics?"; null until they
  /// have answered.
  bool? get shareStats => _shareStats;

  /// Whether this install is counted right now.
  bool get sharing => _shareStats ?? statsDefaultOn;

  /// Whether the one-time statistics question is still open.
  bool get askStats => _shareStats == null && !statsDefaultOn;

  /// The owner's settings as last fetched (kept between launches, so a
  /// forced update still holds without a connection).
  RemoteSettings get settings => _settings;

  UpdateState get update => _settings.updateFor(info.build);

  /// The owner's announcement, unless the user already closed it.
  Notice? get notice {
    final notice = _settings.notice;
    return notice == null || notice.id == _dismissedNotice ? null : notice;
  }

  void _log(String message) => debugPrint('Backend: $message');

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// What the backend is told about this install, and nothing more.
  InstallReport get _report {
    final lang = _language().trim().toLowerCase();
    return InstallReport(
      version: info.version,
      build: info.build,
      lang: lang.length > 8 ? lang.substring(0, 8) : lang,
    );
  }

  String get _today {
    final now = _clock().toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  /// Runs once per launch, after the app is on screen: refreshes the
  /// remote settings and, if the user shares statistics, today's report.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    await refreshSettings();
    await _reportIfDue();
  }

  /// The app came back to the foreground. A run that lasts for days still
  /// learns of a required update and is counted on each day it is used.
  Future<void> resume() async {
    if (!_started) return;
    final asked = _settingsAskedAt;
    if (asked == null || _clock().difference(asked).abs() >= settingsMaxAge) {
      await refreshSettings();
    }
    await _reportIfDue();
  }

  /// Fetches the owner's settings. Returns false when that failed; the
  /// last known settings stay in force.
  Future<bool> refreshSettings() async {
    _settingsAskedAt = _clock();
    try {
      final fetched = await _backend.fetchSettings();
      if (fetched != _settings) {
        _settings = fetched;
        await _prefs.setString(_settingsKey, fetched.encode());
        _notify();
      }
      return true;
    } on BackendException catch (e) {
      _log('settings not refreshed (${e.runtimeType})');
      return false;
    }
  }

  /// At most one report per UTC day, and none unless the user shares.
  Future<void> _reportIfDue() async {
    if (!sharing || !info.isKnown) return;
    final today = _today;
    if (_prefs.getString(_reportDayKey) == today) return;
    try {
      await _backend.reportInstall(_report);
      await _prefs.setString(_reportDayKey, today);
    } on BackendException catch (e) {
      _log('install not reported (${e.runtimeType})');
    }
  }

  /// Records the user's answer. Yes reports straight away; no only stops
  /// reporting ([deleteMyData] removes what was already sent).
  Future<void> setShareStats(bool share) async {
    if (_shareStats == share) return;
    _shareStats = share;
    await _prefs.setBool(_shareKey, share);
    _notify();
    if (share) await _reportIfDue();
  }

  /// Sends a note to the developer. Throws a [BackendException].
  Future<void> sendFeedback(FeedbackDraft draft) =>
      _backend.sendFeedback(draft, _report);

  /// Deletes this install's record, its feedback and its random id from
  /// the backend, and stops sharing. Throws a [BackendException]; sharing
  /// is switched off even then.
  Future<void> deleteMyData() async {
    _shareStats = false;
    await _prefs.setBool(_shareKey, false);
    await _prefs.remove(_reportDayKey);
    _notify();
    await _backend.deleteMyData();
  }

  Future<void> dismissNotice() async {
    final notice = _settings.notice;
    if (notice == null || notice.id == _dismissedNotice) return;
    _dismissedNotice = notice.id;
    await _prefs.setString(_dismissedKey, notice.id);
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
