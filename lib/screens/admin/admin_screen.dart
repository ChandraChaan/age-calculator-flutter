import 'package:agecalculator/models/app_info.dart';
import 'package:agecalculator/screens/admin/admin_feedback_tab.dart';
import 'package:agecalculator/screens/admin/admin_overview_tab.dart';
import 'package:agecalculator/screens/admin/admin_settings_tab.dart';
import 'package:agecalculator/services/app_backend.dart';
import 'package:agecalculator/state/admin_controller.dart';
import 'package:agecalculator/widgets/glass.dart';
import 'package:flutter/material.dart';

const double _maxContentWidth = 720;

/// The owner's console, opened by tapping the version line in Settings
/// seven times.
///
/// Hiding the way in is only tidiness. What an account can read or change
/// is decided by the backend's security rules (firestore.rules): anyone can
/// open this screen, and without admin access it shows them nothing.
class AdminScreen extends StatefulWidget {
  const AdminScreen({
    super.key,
    required this.backend,
    required this.info,
    this.clock = DateTime.now,
  });

  /// Null in a build without a backend.
  final AdminBackend? backend;
  final AppInfo info;
  final DateTime Function() clock;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  AdminController? _admin;

  @override
  void initState() {
    super.initState();
    final backend = widget.backend;
    if (backend != null) {
      _admin = AdminController(backend: backend, clock: widget.clock)..open();
    }
  }

  @override
  void dispose() {
    _admin?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final admin = _admin;
    if (admin == null) {
      return const _GateScaffold(
        child: _GateMessage(
          icon: Icons.cloud_off_rounded,
          title: 'No backend in this build',
          body:
              'This build was made without Firebase values, so there is '
              'nothing to sign in to. See docs/ADMIN.md.',
        ),
      );
    }
    return ListenableBuilder(
      listenable: admin,
      builder: (context, _) => switch (admin.stage) {
        AdminStage.checking => const _GateScaffold(
          child: Center(child: CircularProgressIndicator()),
        ),
        AdminStage.signedOut => _GateScaffold(child: _SignIn(admin: admin)),
        AdminStage.notAdmin => _GateScaffold(child: _NotAdmin(admin: admin)),
        AdminStage.admin => _Dashboard(
          admin: admin,
          info: widget.info,
          clock: widget.clock,
        ),
      },
    );
  }
}

class _GateScaffold extends StatelessWidget {
  const _GateScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Owner console')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _GateMessage extends StatelessWidget {
  const _GateMessage({
    required this.icon,
    required this.title,
    required this.body,
    this.children = const [],
  });

  final IconData icon;
  final String title;
  final String body;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 16),
        Icon(icon, size: 56, color: theme.colorScheme.primary),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          body,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        ...children,
      ],
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}

class _SignIn extends StatelessWidget {
  const _SignIn({required this.admin});

  final AdminController admin;

  @override
  Widget build(BuildContext context) {
    return _GateMessage(
      icon: Icons.admin_panel_settings_rounded,
      title: 'Owner sign-in',
      body:
          'For the developer of Age Calculator. Signing in shows nothing '
          'unless the account has been given admin access.',
      children: [
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: admin.busy ? null : admin.signIn,
          icon: const Icon(Icons.login_rounded),
          label: const Text('Sign in with Google'),
        ),
        if (admin.error case final error?) _ErrorText(error),
        if (admin.offersTestSignIn) _TestSignIn(admin: admin),
      ],
    );
  }
}

/// Email sign-in for a test account in the local emulators. Never built
/// into what users get: debug builds with `USE_EMULATORS` only.
class _TestSignIn extends StatefulWidget {
  const _TestSignIn({required this.admin});

  final AdminController admin;

  @override
  State<_TestSignIn> createState() => _TestSignInState();
}

class _TestSignInState extends State<_TestSignIn> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: GlassCard(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Emulator test account',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Test email'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Test password'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: widget.admin.busy
                    ? null
                    : () => widget.admin.signInForTesting(
                        _email.text.trim(),
                        _password.text,
                      ),
                child: const Text('Sign in to the emulator'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotAdmin extends StatelessWidget {
  const _NotAdmin({required this.admin});

  final AdminController admin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = admin.session!;
    return _GateMessage(
      icon: Icons.lock_outline_rounded,
      title: 'Not an admin',
      body:
          'This account has no admin access, so there is nothing to show. '
          'The owner can grant it with the account below '
          '(docs/ADMIN.md), then tap Check again.',
      children: [
        const SizedBox(height: 24),
        GlassCard(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (session.email case final email?) ...[
                  Text('Account', style: theme.textTheme.labelMedium),
                  SelectableText(email),
                  const SizedBox(height: 12),
                ],
                Text('Account id', style: theme.textTheme.labelMedium),
                SelectableText(session.uid),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: admin.busy ? null : admin.checkAgain,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Check again'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: admin.busy ? null : admin.forgetAccount,
          child: const Text('Sign out and forget this account'),
        ),
        if (admin.error case final error?) _ErrorText(error),
      ],
    );
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({
    required this.admin,
    required this.info,
    required this.clock,
  });

  final AdminController admin;
  final AppInfo info;
  final DateTime Function() clock;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Owner console'),
          actions: [
            IconButton(
              tooltip: 'Sign out',
              onPressed: admin.busy ? null : admin.signOut,
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Feedback'),
              Tab(text: 'App'),
            ],
          ),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxContentWidth),
              child: TabBarView(
                children: [
                  AdminOverviewTab(admin: admin),
                  AdminFeedbackTab(admin: admin),
                  AdminSettingsTab(admin: admin, info: info, clock: clock),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
