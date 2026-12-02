import 'dart:io' show Platform;

import 'package:agecalculator/data/event_storage.dart';
import 'package:agecalculator/home_widget/home_widget_sync.dart';
import 'package:agecalculator/home_widget/widget_launch_action.dart';
import 'package:agecalculator/models/app_info.dart';
import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/screens/app_shell.dart';
import 'package:agecalculator/screens/update_required_screen.dart';
import 'package:agecalculator/services/ads_controller.dart';
import 'package:agecalculator/services/app_backend.dart';
import 'package:agecalculator/services/backend_config.dart';
import 'package:agecalculator/services/device_import.dart';
import 'package:agecalculator/services/firebase_backend.dart';
import 'package:agecalculator/services/link_opener.dart';
import 'package:agecalculator/services/reminder_service.dart';
import 'package:agecalculator/state/backend_controller.dart';
import 'package:agecalculator/state/event_controller.dart';
import 'package:agecalculator/theme/app_theme.dart';
import 'package:agecalculator/widgets/glass.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The optional backend as the app sees it: what the app itself does
/// online, and what the owner's console does.
typedef Backends = ({AppBackend app, AdminBackend admin});

class AgeCalculatorApp extends StatefulWidget {
  const AgeCalculatorApp({
    super.key,
    this.clock,
    this.homeWidgetSync,
    this.reminders,
    this.deviceImport,
    this.ads,
    this.appInfo,
    this.backends,
    this.backendConfig = BackendConfig.fromEnvironment,
    this.openLink = openLinkExternally,
  });

  /// Source of the current time for events; [DateTime.now] when null.
  final DateTime Function()? clock;

  /// Whether to keep the Android home screen widget in step; by default
  /// only on Android.
  final bool? homeWidgetSync;

  /// Whether to schedule reminder notifications; by default only on
  /// Android.
  final bool? reminders;

  /// Whether importing from contacts and calendars is offered; by default
  /// only on Android.
  final bool? deviceImport;

  /// Whether ads may be shown; by default only on Android, and only when a
  /// banner unit is configured (see [AdUnits]).
  final bool? ads;

  /// The running build; read from the platform when null.
  final AppInfo? appInfo;

  /// The backend to talk to. When null, Firebase is used if this build
  /// was made with its values ([backendConfig]); otherwise there is no
  /// backend and the app works exactly as it did before one existed.
  final Backends? backends;

  final BackendConfig backendConfig;

  /// Opens Google Play and announcement links.
  final LinkOpener openLink;

  @override
  State<AgeCalculatorApp> createState() => _AgeCalculatorAppState();
}

class _AgeCalculatorAppState extends State<AgeCalculatorApp> {
  static const _themeKey = 'theme_mode';

  ThemeMode _themeMode = ThemeMode.system;
  EventController? _events;
  HomeWidgetSync? _homeWidget;
  ReminderSync? _reminders;
  DeviceImporter? _importer;
  AdsController? _ads;
  BackendController? _backend;
  AdminBackend? _adminBackend;
  AppInfo _info = AppInfo.unknown;
  WidgetLaunchAction? _initialLaunchAction;
  bool _isLoaded = false;

  // An app left open for days still checks for a required update and
  // counts as active.
  late final _lifecycle = AppLifecycleListener(
    onResume: () => _backend?.resume(),
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
    _load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _homeWidget?.dispose();
    _reminders?.dispose();
    _ads?.dispose();
    _backend?.dispose();
    _events?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_themeKey);
    final clock = widget.clock ?? DateTime.now;
    final events = EventController(
      storage: EventStorage(prefs, newId: generateEventId),
      clock: clock,
      newId: generateEventId,
    );
    await events.load();
    final homeWidget = HomeWidgetSync(
      events: events,
      clock: clock,
      enabled: widget.homeWidgetSync,
    );
    final reminders = ReminderSync(
      events: events,
      clock: clock,
      prefs: prefs,
      enabled: widget.reminders,
    );
    final launchAction =
        await homeWidget.consumeLaunchAction() ??
        await reminders.consumeLaunchAction();
    final info = widget.appInfo ?? await _readAppInfo();
    final backends =
        widget.backends ??
        (widget.backendConfig.isConfigured
            ? createFirebaseBackends(widget.backendConfig)
            : null);
    final backend = backends == null
        ? null
        : BackendController(
            backend: backends.app,
            prefs: prefs,
            info: info,
            language: _phoneLanguage,
            clock: clock,
            statsDefaultOn: widget.backendConfig.statsDefaultOn,
          );

    if (!mounted) {
      homeWidget.dispose();
      reminders.dispose();
      backend?.dispose();
      events.dispose();
      return;
    }

    homeWidget.start();
    reminders.start();
    // After the first frame, so a consent form appears over the app.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ads?.start();
      _backend?.start();
    });
    setState(() {
      _themeMode = _parseThemeMode(saved);
      _events = events;
      _homeWidget = homeWidget;
      _reminders = reminders;
      _importer = DeviceImporter(enabled: widget.deviceImport);
      _ads = AdsController(enabled: widget.ads);
      _backend = backend;
      _adminBackend = backends?.admin;
      _info = info;
      _initialLaunchAction = launchAction;
      _isLoaded = true;
    });
  }

  /// The version and build of this app, or unknown when the platform
  /// cannot say. Like the app's other platform features, only asked for on
  /// Android (and on the web, where the debug build runs for local checks).
  static Future<AppInfo> _readAppInfo() async {
    if (!kIsWeb && !Platform.isAndroid) return AppInfo.unknown;
    try {
      final package = await PackageInfo.fromPlatform();
      return AppInfo.parse(
        version: package.version,
        build: package.buildNumber,
      );
    } catch (_) {
      return AppInfo.unknown;
    }
  }

  /// The phone's language code (`en`, `hi`); never the region.
  static String _phoneLanguage() =>
      WidgetsBinding.instance.platformDispatcher.locale.languageCode;

  ThemeMode _parseThemeMode(String? value) {
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  String _themeModeToString(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, _themeModeToString(mode));

    if (!mounted) return;

    setState(() => _themeMode = mode);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Age Calculator',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: _isLoaded ? _themeMode : ThemeMode.system,
      // Lets every frosted surface share one backdrop read.
      builder: (context, child) => BackdropGroup(child: _updateGate(child!)),
      home: _isLoaded ? _home() : const _LoadingScreen(),
    );
  }

  Widget _home() {
    return AppShell(
      events: _events!,
      clock: widget.clock ?? DateTime.now,
      themeMode: _themeMode,
      onThemeChanged: _setThemeMode,
      initialLaunchAction: _initialLaunchAction,
      launchActions: _homeWidget?.launchActions,
      reminderTaps: _reminders?.taps,
      reminders: _reminders,
      importer: _importer,
      ads: _ads,
      backend: _backend,
      adminBackend: _adminBackend,
      info: _info,
      openLink: widget.openLink,
    );
  }

  /// Covers the whole app, pushed screens included, while the owner
  /// requires a newer build. Everything underneath stays alive, so nothing
  /// typed is lost if the requirement is lifted.
  Widget _updateGate(Widget app) {
    final backend = _backend;
    if (backend == null) return app;
    return ListenableBuilder(
      listenable: backend,
      child: app,
      builder: (context, app) {
        final required = backend.update == UpdateState.required;
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(offstage: required, child: app),
            // Outside the navigator, so it brings its own backdrop.
            if (required)
              GlassBackdrop(
                child: UpdateRequiredScreen(openLink: widget.openLink),
              ),
          ],
        );
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
