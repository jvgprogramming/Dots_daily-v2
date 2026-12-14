import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'services/notification_service.dart';
import 'theme/app_theme.dart';
import 'widgets/motion.dart';
import 'widgets/layout/auth_backdrop.dart';
import 'widgets/layout/floating_nav_bar.dart';
import 'widgets/ui/buttons.dart';
import 'widgets/ui/editorial.dart';
import 'widgets/ui/surfaces.dart';
import 'providers/auth_provider.dart';
import 'providers/medications_provider.dart';
import 'pages/dashboard_page.dart';
import 'pages/reminder_page.dart';
import 'pages/calendar_page.dart';
import 'pages/alarm_ringing_page.dart';
import 'pages/chatbot_page.dart';
import 'pages/symptoms_page.dart';
import 'providers/symptoms_provider.dart';
import 'pages/test_alarm_page.dart';
import 'pages/profile_page.dart';
import 'pages/account_setup_page.dart';
import 'models/medication.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize notification service
  final notificationService = NotificationService();
  await notificationService.initialize();

  // The alarm may have started the app itself (full-screen intent while the
  // phone was locked and the process was dead). Capture its payload now, so
  // once the first frame is up the ringing screen can be opened over it.
  final alarmLaunchPayload = await notificationService.launchPayload();

  runApp(MyApp(alarmLaunchPayload: alarmLaunchPayload));
}

/// Light only until every page reads colors from `context.palette`; pages
/// still on the light-only `AppColors` constants would look broken in dark
/// mode. Set to [ThemeMode.system] to preview dark mode on the updated
/// screens (login, home).
const ThemeMode appThemeMode = ThemeMode.light;

/// Global navigator key so notification taps can open the ringing screen
/// even when the app is restored from the background.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.alarmLaunchPayload});

  /// Non-null when an alarm notification started the app itself.
  final String? alarmLaunchPayload;

  @override
  Widget build(BuildContext context) {
    // Notification taps route into the app: open the alarm ringing screen.
    NotificationService.onAlarmTap = (payload) {
      // A nurse update: opening the app is all it needs (the sync that runs on
      // resume pulls in the new review state).
      if (payload == 'vot') return;
      if (payload != null && payload.startsWith('alarm:')) {
        final id = payload.substring('alarm:'.length);
        final alarm = _findAlarmById(id);
        if (alarm != null) {
          AlarmRingingPage.open(navigatorKey.currentContext!, alarm);
          return;
        }
      }
      // Fallback: open the reminder settings.
      final ctx = navigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          const SnackBar(
            content: Text(
              'Medication reminder — open the Reminder tab for details',
            ),
          ),
        );
      }
    };

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(
          create: (_) {
            final meds = MedicationsProvider();
            // Startup restore: re-arm the saved daily reminder (covers reboot
            // and app updates, which clear scheduled alarms) and resurface any
            // offline-queued proof uploads so they retry.
            meds.restoreAndArmReminder();
            meds.restoreQueue();
            return meds;
          },
        ),
        ChangeNotifierProvider(create: (_) => SymptomsProvider()),
      ],
      child: MaterialApp(
        title: 'DOTS Daily',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: appThemeMode,
        home: AlarmLaunchGate(alarmLaunchPayload: alarmLaunchPayload),
      ),
    );
  }

  Alarm? _findAlarmById(String id) {
    // The provider is not accessible above MaterialApp, so look it up via
    // the navigator context instead.
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return null;
    final meds = Provider.of<MedicationsProvider>(ctx, listen: false);
    try {
      return meds.alarms.firstWhere((a) => a.id == id);
    } catch (_) {
      return null;
    }
  }
}

/// Opens the ringing screen once, if the app was started by an alarm.
///
/// Waits a frame so the navigator and providers exist before pushing over
/// them, then stays out of the way (renders nothing) for the app's lifetime.
class AlarmLaunchGate extends StatefulWidget {
  final String? alarmLaunchPayload;

  const AlarmLaunchGate({super.key, this.alarmLaunchPayload});

  @override
  State<AlarmLaunchGate> createState() => _AlarmLaunchGateState();
}

class _AlarmLaunchGateState extends State<AlarmLaunchGate> {
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _openAlarmIfNeeded());
  }

  void _openAlarmIfNeeded() {
    if (_handled || !mounted) return;
    _handled = true;

    final payload = widget.alarmLaunchPayload;
    if (payload == null || !payload.startsWith('alarm:')) return;

    final id = payload.substring('alarm:'.length);
    final meds = Provider.of<MedicationsProvider>(context, listen: false);
    try {
      final alarm = meds.alarms.firstWhere((a) => a.id == id);
      AlarmRingingPage.open(context, alarm);
    } catch (_) {
      // Unknown id — nothing to ring for; the app opens normally.
    }
  }

  @override
  Widget build(BuildContext context) => const MainShell();
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _currentIndex = 0;

  /// Last foreground re-sync, so flipping between apps doesn't spam the API.
  DateTime? _lastResumeSync;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// There is no push service, so coming back to the app is when a nurse's
  /// decision (verified / rejected / record again) is picked up: the sync
  /// uploads queued proofs, reloads the calendar and turns new clinic messages
  /// into phone notifications.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!context.read<AuthProvider>().isLoggedIn) return;
    final now = DateTime.now();
    if (_lastResumeSync != null &&
        now.difference(_lastResumeSync!) < const Duration(seconds: 30)) {
      return;
    }
    _lastResumeSync = now;
    context.read<MedicationsProvider>().refresh();
  }

  /// Guards the once-per-session pull of the signed-in patient's regimen and
  /// dose history from the backend.
  bool _pulledFromBackend = false;

  static const _tabs = [
    ('dashboard', 'Home', Icons.home_outlined, Icons.home_rounded),
    ('reminder', 'Reminder', Icons.alarm_outlined, Icons.alarm_rounded),
    (
      'calendar',
      'Calendar',
      Icons.calendar_month_outlined,
      Icons.calendar_month_rounded,
    ),
    ('chatbot', 'Chat', Icons.chat_outlined, Icons.chat_rounded),
    (
      'symptoms',
      'Symptoms',
      Icons.monitor_heart_outlined,
      Icons.monitor_heart_rounded,
    ),
  ];

  /// Direction of the last tab change (-1 left, 1 right), so the new tab
  /// slides in from the side it lives on.
  int _direction = 0;

  void _onTabTapped(int index) {
    if (index == _currentIndex) return;
    setState(() {
      _direction = index > _currentIndex ? 1 : -1;
      _currentIndex = index;
    });
  }

  /// Push a full-screen page above the tab shell (with its own back button).
  Future<void> _pushPage(String route) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => _buildPushedPage(route)));
  }

  Widget _buildPushedPage(String route) {
    switch (route) {
      case 'profile':
        return const ProfilePage();
      case 'test-alarm':
        return const TestAlarmPage();
      default:
        return const ProfilePage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (!auth.isLoggedIn) {
      // The next sign-in belongs to whoever logs in next, so pull again then.
      _pulledFromBackend = false;
      // Land the next session on Home rather than whichever tab was open.
      _currentIndex = 0;
      return const LoginPage();
    }

    if (!_pulledFromBackend) {
      _pulledFromBackend = true;
      // Deferred a frame so the fetch starts with the providers settled.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<MedicationsProvider>().refresh();
      });
    }

    final palette = context.palette;

    return Scaffold(
      backgroundColor: palette.background,
      // Pages scroll under the floating glass nav bar. With extendBody the
      // Scaffold adds the bar's height to the body's bottom padding, so every
      // page can still scroll its last item clear of the bar.
      extendBody: true,
      body: PageBackdrop(
        // AnimatedSwitcher cross-fades whenever its child's key changes, so
        // keying each tab by its index animates tab changes: a fade plus a
        // 12px slide in the direction of travel.
        child: AnimatedSwitcher(
          duration: Motion.reduced(context) ? Duration.zero : Motion.medium,
          switchInCurve: Motion.emphasized,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (current, previous) => Stack(
            children: [...previous, ?current],
          ),
          transitionBuilder: (child, animation) {
            final incoming = child.key == ValueKey(_currentIndex);
            final dx = 12.0 * _direction * (incoming ? 1 : -1);
            return FadeTransition(
              opacity: animation,
              child: AnimatedBuilder(
                animation: animation,
                child: child,
                builder: (context, child) => Transform.translate(
                  offset: Offset(dx * (1 - animation.value), 0),
                  child: child,
                ),
              ),
            );
          },
          child: KeyedSubtree(
            key: ValueKey(_currentIndex),
            child: _buildTab(_tabs[_currentIndex].$1),
          ),
        ),
      ),
      bottomNavigationBar: FloatingNavBar(
        index: _currentIndex,
        onSelect: _onTabTapped,
        items: [
          for (final tab in _tabs) NavItem(tab.$2, tab.$3, tab.$4),
        ],
      ),
    );
  }

  Widget _buildTab(String view) {
    switch (view) {
      case 'dashboard':
        return DashboardPage(
          onViewChange: (v) {
            final index = _tabs.indexWhere((t) => t.$1 == v);
            if (index != -1) {
              _onTabTapped(index);
            } else {
              _pushPage(v);
            }
          },
        );
      case 'reminder':
        return ReminderPage(
          onViewChange: (v) {
            final index = _tabs.indexWhere((t) => t.$1 == v);
            if (index != -1) _onTabTapped(index);
          },
        );
      case 'calendar':
        return CalendarPage(
          onViewChange: (v) {
            final index = _tabs.indexWhere((t) => t.$1 == v);
            if (index != -1) _onTabTapped(index);
          },
        );
      case 'chatbot':
        return ChatbotPage(
          onViewChange: (v) {
            final index = _tabs.indexWhere((t) => t.$1 == v);
            if (index != -1) _onTabTapped(index);
          },
        );
      case 'symptoms':
        return SymptomsPage(
          onViewChange: (v) {
            final index = _tabs.indexWhere((t) => t.$1 == v);
            if (index != -1) _onTabTapped(index);
          },
        );
      default:
        return DashboardPage(
          onViewChange: (v) {
            final index = _tabs.indexWhere((t) => t.$1 == v);
            if (index != -1) {
              _onTabTapped(index);
            } else {
              _pushPage(v);
            }
          },
        );
    }
  }
}

// =====================================================================
// Login Page
// =====================================================================

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  /// Bumped on every failed sign-in so the form shakes.
  int _failures = 0;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    setState(() => _loading = true);
    final auth = context.read<AuthProvider>();
    await auth.login(_emailController.text, _passwordController.text);
    if (!mounted) return;
    setState(() => _loading = false);

    // Registered by the health center but never activated: go straight to the
    // code step for this email instead of showing an error.
    if (auth.needsActivation) {
      _openAccountSetup(AccountSetupMode.activate, sendCodeNow: true);
      return;
    }

    if (!auth.isLoggedIn && auth.error != null) {
      setState(() => _failures++);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.error!),
          backgroundColor: context.palette.danger,
        ),
      );
    }
  }

  void _openAccountSetup(AccountSetupMode mode, {bool sendCodeNow = false}) {
    _passwordController.clear();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AccountSetupPage(
          initialEmail: _emailController.text,
          mode: mode,
          sendCodeOnOpen: sendCodeNow,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final topInset = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: p.background,
      body: AuthBackdrop(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, topInset + 12, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                children: [
                  FadeSlideIn(
                    scale: true,
                    child: AuthEmblem(
                      child: Image.asset(
                        'assets/images/logo.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  FadeSlideIn(
                    index: 1,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'DOTS ',
                            style: AppType.displayLight(Colors.white, size: 32),
                          ),
                          TextSpan(
                            text: 'Daily',
                            style: AppType.displayBold(Colors.white, size: 32),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FadeSlideIn(
                    index: 2,
                    child: Text(
                      'Your TB treatment companion',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withValues(alpha: 0.82),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  FadeSlideIn(
                    index: 3,
                    offset: 28,
                    child: ShakeOnChange(
                      trigger: _failures,
                      child: _buildFormCard(p),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FadeSlideIn(
                    index: 4,
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'First time here?',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: p.textSecondary,
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              _openAccountSetup(AccountSetupMode.activate),
                          child: const Text(
                            'Activate your account',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  FadeSlideIn(
                    index: 5,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 14,
                          color: p.textTertiary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Use the account your health center gave you',
                            style: TextStyle(
                              fontSize: 12,
                              color: p.textTertiary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormCard(AppPalette p) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: p.borderLight),
        boxShadow: p.elevatedShadow,
      ),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Eyebrow('SIGN IN'),
            const SizedBox(height: 6),
            const EditorialTitle(
              light: 'back',
              bold: 'Welcome',
              boldFirst: true,
              size: 28,
            ),
            const SizedBox(height: 6),
            Text(
              'Enter your details to continue.',
              style: TextStyle(fontSize: 13.5, color: p.textSecondary),
            ),
            const SizedBox(height: 22),
            TextField(
              controller: _emailController,
              decoration: pillInput(
                context,
                label: 'Email',
                hint: 'you@example.com',
                icon: Icons.email_outlined,
              ),
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passwordController,
              decoration: pillInput(
                context,
                label: 'Password',
                hint: 'Enter your password',
                icon: Icons.lock_outlined,
                suffix: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: AnimatedSwitcher(
                    duration: Motion.fast,
                    transitionBuilder: (child, a) =>
                        ScaleTransition(scale: a, child: child),
                    child: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      key: ValueKey(_obscure),
                      color: p.textTertiary,
                    ),
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              obscureText: _obscure,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _handleLogin(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _openAccountSetup(AccountSetupMode.reset),
                child: const Text('Forgot password?'),
              ),
            ),
            const SizedBox(height: 6),
            PillButton(
              label: 'Sign In',
              icon: Icons.arrow_forward_rounded,
              busy: _loading,
              onPressed: _handleLogin,
            ),
          ],
        ),
      ),
    );
  }
}
