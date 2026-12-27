import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/app_errors.dart';
import 'core/app_lock.dart';
import 'core/app_messenger.dart';
import 'core/features.dart';
import 'features/arrival/arrival_places.dart';
import 'core/locale_controller.dart';
import 'core/supabase_config.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/auth_screen.dart';
import 'features/home_widget/home_widget.dart';
import 'features/lock/lock_gate.dart';
import 'features/location/location_sharing_service.dart';
import 'features/notifications/closed_app_news.dart';
import 'features/shell/home_shell.dart';
import 'welcome_screen.dart';

export 'core/app_errors.dart' show authErrorMessage;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Inter',
    ], await rootBundle.loadString('assets/fonts/inter/OFL.txt'));
  });

  final themeController = ThemeController();
  final localeController = LocaleController();
  final features = FeaturesController();
  final appLock = AppLock();
  final arrivalPlaces = ArrivalPlaces();
  await Future.wait([
    Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey),
    themeController.initialize(),
    localeController.initialize(),
    features.initialize(),
    appLock.initialize(),
    arrivalPlaces.initialize(),
  ]);
  LocationSharingService.initialize(
    languageCode:
        (localeController.locale ??
                LocaleController.resolve(
                  WidgetsBinding.instance.platformDispatcher.locales,
                  LocaleController.supported,
                ))
            .languageCode,
  );

  runApp(
    TogetherApp(
      themeController: themeController,
      localeController: localeController,
      features: features,
      appLock: appLock,
      arrivalPlaces: arrivalPlaces,
    ),
  );
}

class TogetherApp extends StatelessWidget {
  const TogetherApp({
    super.key,
    required this.themeController,
    required this.localeController,
    required this.features,
    required this.appLock,
    required this.arrivalPlaces,
  });

  final ThemeController themeController;
  final LocaleController localeController;
  final FeaturesController features;
  final AppLock appLock;
  final ArrivalPlaces arrivalPlaces;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([themeController, localeController]),
      builder: (context, _) => MaterialApp(
        title: 'Together',
        scaffoldMessengerKey: appMessenger,
        debugShowCheckedModeBanner: false,
        theme: TogetherTheme.light(seed: themeController.seedColor),
        darkTheme: TogetherTheme.dark(seed: themeController.seedColor),
        themeMode: themeController.materialThemeMode,
        locale: localeController.locale,
        supportedLocales: LocaleController.supported,
        localeListResolutionCallback: LocaleController.resolve,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => LockGate(
          lock: appLock,
          child: _SystemBars(child: child!),
        ),
        home: AuthGate(
          themeController: themeController,
          localeController: localeController,
          features: features,
          appLock: appLock,
          arrivalPlaces: arrivalPlaces,
        ),
      ),
    );
  }
}

/// Lets the pages go on behind the clock and the phone's own buttons, on older
/// phones too. The signs there are dark on a light page and light on a dark one.
class _SystemBars extends StatelessWidget {
  const _SystemBars({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final signs = dark ? Brightness.light : Brightness.dark;
    // Before Android 10 the bar at the bottom has a place of its own.
    final overThePage = MediaQuery.viewPaddingOf(context).bottom > 0;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: signs,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: overThePage
            ? Colors.transparent
            : theme.scaffoldBackgroundColor,
        systemNavigationBarIconBrightness: signs,
      ),
      child: child,
    );
  }
}

/// Shows the app to signed-in people and the welcome page to everyone else.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.themeController,
    required this.localeController,
    required this.features,
    required this.appLock,
    required this.arrivalPlaces,
  });

  final ThemeController themeController;
  final LocaleController localeController;
  final FeaturesController features;
  final AppLock appLock;
  final ArrivalPlaces arrivalPlaces;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _client = Supabase.instance.client;
  late final StreamSubscription<AuthState> _subscription;
  late Session? _session = _client.auth.currentSession;
  bool _choosingPassword = false;

  @override
  void initState() {
    super.initState();
    _subscription = _client.auth.onAuthStateChange.listen(
      _onAuthState,
      onError: _onAuthError,
    );
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  void _onAuthState(AuthState state) {
    if (!mounted) return;
    final recovering = state.event == AuthChangeEvent.passwordRecovery;
    // A token refresh once an hour is no reason to rebuild anything.
    if (!recovering && state.session?.user.id == _session?.user.id) return;
    // The pages on top belong to who was here before. A link from the mail
    // arrives while the sign-in page is still open.
    Navigator.of(context).popUntil((route) => route.isFirst);
    // Also when the server ended the session: nobody is signed in to be told.
    if (state.session == null) {
      unawaited(ClosedAppNews.forgetPhone());
      unawaited(HomeWidgetUpdater.forget());
    }
    setState(() {
      _session = state.session;
      if (recovering) _choosingPassword = true;
      if (state.session == null) _choosingPassword = false;
    });
  }

  /// An email link that is too old arrives here.
  void _onAuthError(Object error) {
    if (!mounted || isNetworkError(error)) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(friendlyError(context, error))));
  }

  void _openAuth({required bool register}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AuthScreen(
          api: SupabaseAuthApi(_client),
          initialIsRegister: register,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session == null) {
      return WelcomeScreen(
        locale: Localizations.localeOf(context),
        onLocaleChanged: widget.localeController.setLocale,
        onCreateAccount: () => _openAuth(register: true),
        onLogIn: () => _openAuth(register: false),
      );
    }
    if (_choosingPassword) {
      return NewPasswordScreen(
        api: SupabaseAuthApi(_client),
        onDone: () => setState(() => _choosingPassword = false),
      );
    }
    return HomeShell(
      key: ValueKey(session.user.id),
      client: _client,
      themeController: widget.themeController,
      localeController: widget.localeController,
      features: widget.features,
      appLock: widget.appLock,
      arrivalPlaces: widget.arrivalPlaces,
    );
  }
}
