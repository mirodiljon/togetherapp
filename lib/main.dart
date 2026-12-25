import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

import 'pairing_screen.dart';
import 'notes_screen.dart';
import 'core/theme/app_theme.dart';
import 'core/supabase_config.dart';
import 'location_screen.dart';
import 'location_sharing_service.dart';
import 'welcome_screen.dart';
import 'features/home/together_v3_home.dart';
import 'features/chat/together_v3_chat.dart';
import 'features/memories/together_v3_memories.dart';
import 'features/profile/together_v3_profile.dart';
import 'features/profile/together_v3_edit_profile.dart';
import 'features/settings/together_v3_settings.dart';
import 'core/theme/theme_controller.dart';

const purple = TogetherColors.primary;
final supabase = Supabase.instance.client;

String authErrorMessage(String message) {
  final normalized = message.toLowerCase();

  if (normalized.contains('redirect') &&
      (normalized.contains('not allowed') ||
          normalized.contains('allow list'))) {
    return 'Email orqali kirish havolasi ishlashi uchun Supabase Auth '
        'together://login-callback manzilini qo‘shing.';
  }
  if (normalized.contains('invalid login credentials')) {
    return 'Email yoki parol noto‘g’ri.';
  }
  if (normalized.contains('email not confirmed')) {
    return 'Avval emailingizga yuborilgan havola orqali manzilni tasdiqlang.';
  }
  if (normalized.contains('already registered') ||
      normalized.contains('already exists')) {
    return 'Bu email bilan akkaunt mavjud. Kirish bo‘limidan urinib ko‘ring.';
  }
  if (normalized.contains('invalid email')) {
    return 'Email manzili noto‘g’ri. Iltimos, qayta tekshiring.';
  }
  if (normalized.contains('password') &&
      (normalized.contains('weak') || normalized.contains('least'))) {
    return 'Parol kuchsiz. Uzunroq va murakkabroq parol tanlang.';
  }

  return 'Kutilmagan xatolik yuz berdi. Qayta urinib ko‘ring.';
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  LocationSharingService.initialize();

  // One theme controller for the whole app. Settings, Home and Profile all
  // change this same instance, and MaterialApp listens to it.
  final themeController = ThemeController();
  await themeController.initialize();

  runApp(TogetherApp(themeController: themeController));
}

class TogetherApp extends StatelessWidget {
  const TogetherApp({required this.themeController, super.key});

  final ThemeController themeController;

  void _setDarkMode(bool enabled) {
    themeController.setThemeMode(
      enabled ? ThemeModeOption.dark : ThemeModeOption.light,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Together',
        themeMode: themeController.materialThemeMode,
        theme: TogetherTheme.light,
        darkTheme: TogetherTheme.dark,
        locale: const Locale('uz'),
        supportedLocales: const [Locale('uz'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: AuthGate(
          themeController: themeController,
          onDarkModeChanged: _setDarkMode,
        ),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({
    required this.themeController,
    required this.onDarkModeChanged,
    super.key,
  });

  final ThemeController themeController;
  final ValueChanged<bool> onDarkModeChanged;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (supabase.auth.currentSession != null) {
          return HomeScreen(
            // The effective brightness also covers "system" theme mode.
            darkModeEnabled: Theme.of(context).brightness == Brightness.dark,
            onDarkModeChanged: onDarkModeChanged,
            themeController: themeController,
          );
        }
        return WelcomeScreen(
          onCreateAccount: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const AuthScreen(initialIsRegister: true),
            ),
          ),
          onLogIn: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const AuthScreen(initialIsRegister: false),
            ),
          ),
        );
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({this.initialIsRegister = true, super.key});

  final bool initialIsRegister;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final confirmPassword = TextEditingController();

  bool isRegister = true;
  bool loading = false;
  bool passwordVisible = false;
  bool confirmPasswordVisible = false;

  @override
  void initState() {
    super.initState();
    isRegister = widget.initialIsRegister;
  }

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    confirmPassword.dispose();
    super.dispose();
  }

  void showMessage(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> resetPassword() async {
    final userEmail = email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(userEmail)) {
      showMessage('Avval elektron pochta manzilingizni kiriting.');
      return;
    }
    try {
      await supabase.auth.resetPasswordForEmail(
        userEmail,
        redirectTo: 'together://login-callback',
      );
      if (mounted) {
        showMessage('Parolni tiklash havolasi emailingizga yuborildi.');
      }
    } on AuthException catch (e) {
      if (mounted) showMessage(authErrorMessage(e.message));
    } catch (e) {
      if (mounted) showMessage('Tiklash havolasini yuborib bo‘lmadi: $e');
    }
  }

  Future<void> submit() async {
    final userEmail = email.text.trim();
    final userPassword = password.text;

    if (isRegister && name.text.trim().isEmpty) {
      showMessage('Ismingizni kiriting.');
      return;
    }

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(userEmail)) {
      showMessage('Email manzilni tekshiring.');
      return;
    }

    if (userPassword.length < 6) {
      showMessage('Parol kamida 6 ta belgidan iborat bo‘lsin.');
      return;
    }

    if (isRegister && userPassword != confirmPassword.text) {
      showMessage('Parollar bir xil emas.');
      return;
    }

    setState(() => loading = true);

    try {
      if (isRegister) {
        final result = await supabase.auth.signUp(
          email: userEmail,
          password: userPassword,
          emailRedirectTo: 'together://login-callback',
          data: {'display_name': name.text.trim()},
        );

        if (mounted && result.session == null) {
          showMessage('Emailingizni tekshiring va tasdiqlang.');
        }
      } else {
        await supabase.auth.signInWithPassword(
          email: userEmail,
          password: userPassword,
        );
      }
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on AuthException catch (e) {
      if (mounted) showMessage(authErrorMessage(e.message));
    } catch (e) {
      if (mounted) showMessage('Kutilmagan xatolik yuz berdi: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = isRegister ? 'Hisob yaratish' : 'Kirish';
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Orqaga',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
        title: Text(title),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 390),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isRegister
                        ? 'Boshlash uchun hisobingizni yarating.'
                        : 'Xush kelibsiz! Davom etish uchun kiring.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.65),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Center(
                    child: Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        color: purple.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isRegister
                            ? Icons.person_add_alt_1_rounded
                            : Icons.mark_email_unread_rounded,
                        color: purple,
                        size: 42,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (isRegister) ...[
                    TextField(
                      controller: name,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'Ism'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Elektron pochta',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: password,
                    obscureText: !passwordVisible,
                    textInputAction: isRegister
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onSubmitted: (_) => isRegister ? null : submit(),
                    decoration: InputDecoration(
                      labelText: 'Parol',
                      suffixIcon: IconButton(
                        tooltip: passwordVisible
                            ? 'Parolni yashirish'
                            : 'Parolni ko‘rsatish',
                        onPressed: () =>
                            setState(() => passwordVisible = !passwordVisible),
                        icon: Icon(
                          passwordVisible
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                  ),
                  if (isRegister) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: confirmPassword,
                      obscureText: !confirmPasswordVisible,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: 'Parolni tasdiqlang',
                        suffixIcon: IconButton(
                          tooltip: confirmPasswordVisible
                              ? 'Parolni yashirish'
                              : 'Parolni ko‘rsatish',
                          onPressed: () => setState(
                            () => confirmPasswordVisible =
                                !confirmPasswordVisible,
                          ),
                          icon: Icon(
                            confirmPasswordVisible
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: resetPassword,
                        child: const Text('Parolni unutdingizmi?'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: loading ? null : submit,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: loading
                          ? const SizedBox(
                              key: ValueKey('auth-loading'),
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              isRegister ? 'Ro‘yxatdan o‘tish' : 'Kirish',
                              key: const ValueKey('auth-label'),
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          isRegister
                              ? 'Hisobingiz bormi? '
                              : 'Hisobingiz yo‘qmi? ',
                        ),
                        TextButton(
                          onPressed: loading
                              ? null
                              : () => setState(() => isRegister = !isRegister),
                          child: Text(
                            isRegister ? 'Kirish' : 'Ro‘yxatdan o‘tish',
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
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.darkModeEnabled,
    required this.onDarkModeChanged,
    required this.themeController,
    super.key,
  });

  final bool darkModeEnabled;
  final ValueChanged<bool> onDarkModeChanged;
  final ThemeController themeController;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? profile;
  Map<String, dynamic>? partnerProfile;
  String? coupleId;
  String? avatarUrl;
  String? partnerAvatarUrl;
  DateTime? coupleCreatedAt;
  bool partnerOnline = false;
  bool locationSharingActive = false;
  final int _unreadNotificationCount = 0;
  bool loading = true;
  String? error;
  int selectedIndex = 0;
  final List<int> _tabHistory = [];

  Color get darkText => Theme.of(context).colorScheme.onSurface;
  Color get lightPurple => Theme.of(context).brightness == Brightness.dark
      ? purple.withValues(alpha: 0.18)
      : const Color(0xFFF0EAFE);

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  Future<void> loadProfile() async {
    try {
      final user = supabase.auth.currentUser!;

      var result = await supabase
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (result == null) {
        await supabase.from('profiles').upsert({
          'id': user.id,
          'display_name': user.userMetadata?['display_name'] ?? '',
          'bio': '',
        });

        result = await supabase
            .from('profiles')
            .select()
            .eq('id', user.id)
            .single();
      }

      String? url;
      final path = result['avatar_path'];

      if (path != null && path.toString().isNotEmpty) {
        url = await supabase.storage
            .from('avatars')
            .createSignedUrl(path.toString(), 3600);
      }

      Map<String, dynamic>? pairedProfile;
      String? pairedAvatarUrl;
      String? pairedCoupleId;
      try {
        final pairInfo = await supabase.rpc('get_my_pairing_info');
        if (pairInfo is Map && pairInfo['is_paired'] == true) {
          pairedCoupleId = pairInfo['couple_id']?.toString();
          final rawProfile = pairInfo['partner_profile'];
          if (rawProfile is Map) {
            pairedProfile = Map<String, dynamic>.from(rawProfile);
            final partnerPath = pairedProfile['avatar_path'];
            if (partnerPath != null && partnerPath.toString().isNotEmpty) {
              pairedAvatarUrl = await supabase.storage
                  .from('avatars')
                  .createSignedUrl(partnerPath.toString(), 3600);
            }
          }
        }
      } catch (_) {
        // Use the member tables if the optional pairing RPC is unavailable.
      }

      if (pairedProfile == null) {
        final membership = await supabase
            .from('couple_members')
            .select('couple_id')
            .eq('user_id', user.id)
            .maybeSingle();
        pairedCoupleId = membership?['couple_id']?.toString();
        if (pairedCoupleId != null) {
          final partnerMembership = await supabase
              .from('couple_members')
              .select('user_id')
              .eq('couple_id', pairedCoupleId)
              .neq('user_id', user.id)
              .maybeSingle();
          final partnerId = partnerMembership?['user_id']?.toString();
          if (partnerId != null) {
            pairedProfile = await supabase
                .from('profiles')
                .select()
                .eq('id', partnerId)
                .maybeSingle();
            final partnerPath = pairedProfile?['avatar_path']?.toString();
            if (partnerPath != null && partnerPath.isNotEmpty) {
              pairedAvatarUrl = await supabase.storage
                  .from('avatars')
                  .createSignedUrl(partnerPath, 3600);
            }
          }
        }
      }

      // When the pair was created (for the "days together" counter) and
      // whether the partner was recently active. Both are optional extras:
      // a failure here must not block the home screen.
      DateTime? pairedSince;
      var pairedPartnerOnline = false;
      if (pairedCoupleId != null) {
        try {
          final couple = await supabase
              .from('couples')
              .select('created_at')
              .eq('id', pairedCoupleId)
              .maybeSingle();
          pairedSince = DateTime.tryParse(
            couple?['created_at']?.toString() ?? '',
          )?.toLocal();
        } catch (_) {}

        final partnerId = pairedProfile?['id']?.toString();
        if (partnerId != null) {
          try {
            final presence = await supabase
                .from('couple_presence')
                .select('last_seen_at')
                .eq('couple_id', pairedCoupleId)
                .eq('user_id', partnerId)
                .maybeSingle();
            final lastSeen = DateTime.tryParse(
              presence?['last_seen_at']?.toString() ?? '',
            )?.toLocal();
            if (lastSeen != null) {
              final age = DateTime.now().difference(lastSeen);
              pairedPartnerOnline =
                  !age.isNegative && age <= const Duration(seconds: 75);
            }
          } catch (_) {}
        }
      }

      if (!mounted) return;

      setState(() {
        profile = result;
        coupleId = pairedCoupleId;
        coupleCreatedAt = pairedSince;
        partnerOnline = pairedPartnerOnline;
        avatarUrl = url;
        partnerProfile = pairedProfile;
        partnerAvatarUrl = pairedAvatarUrl;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
        error = e.toString();
      });
    }
  }

  Future<void> editProfile() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(
          initialName: profile?['display_name'] ?? '',
          initialBio: profile?['bio'] ?? '',
          initialPhone: profile?['phone_number'] ?? '',
          initialEmoji: profile?['emoji_status'] ?? '😊',
          initialAvatarPath: profile?['avatar_path'],
        ),
      ),
    );

    if (result == true) {
      setState(() => loading = true);
      await loadProfile();
    }
  }

  Future<void> _managePairDisconnect() async {
    try {
      final result = await supabase.rpc('get_pair_disconnect_status');
      final status = result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
      final requestedByMe = status['requested_by_me'] == true;
      final requestedByPartner = status['requested_by_partner'] == true;

      if (!mounted) return;
      final action = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            requestedByPartner
                ? 'Juftlikni uzish so‘rovi'
                : requestedByMe
                ? 'Tasdiq kutilmoqda'
                : 'Juftlikni uzish',
          ),
          content: Text(
            requestedByPartner
                ? 'Juftingiz juftlikni uzishni so‘radi. Rozilik bildirsangiz, '
                      'ulanish bekor qilinadi. Bu amalni faqat siz ham alohida '
                      'tasdiqlasangiz bajariladi.'
                : requestedByMe
                ? 'So‘rovingiz juftingiz tasdig‘ini kutmoqda. Juftlik '
                      'ikkalangiz ham tasdiqlagandan keyingina uziladi. '
                      'Xohlasangiz, so‘rovingizni bekor qilishingiz mumkin.'
                : 'Bu vaqtinchalik funksiya. So‘rov juftingizga ko‘rsatiladi; '
                      'juftlik faqat u ham alohida tasdiqlagandan keyin uziladi.',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, requestedByPartner ? 'decline' : null),
              child: Text(requestedByPartner ? 'Rad etish' : 'Yopish'),
            ),
            if (requestedByMe && !requestedByPartner)
              OutlinedButton(
                onPressed: () => Navigator.pop(context, 'cancel'),
                child: const Text('So‘rovni bekor qilish'),
              ),
            if (!requestedByMe || requestedByPartner)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () => Navigator.pop(context, 'approve'),
                child: Text(
                  requestedByPartner ? 'Men ham roziman' : 'So‘rov yuborish',
                ),
              ),
          ],
        ),
      );

      if (action == null || !mounted) return;
      if (action == 'decline') {
        await supabase.rpc('decline_pair_disconnect_request');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Uzish so‘rovi rad etildi.')),
          );
        }
        return;
      }
      if (action == 'cancel') {
        await supabase.rpc('cancel_pair_disconnect_request');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Uzish so‘rovi bekor qilindi.')),
          );
        }
        return;
      }

      final disconnected = await supabase.rpc('request_pair_disconnect');
      if (disconnected == true) {
        Object? locationStopError;
        try {
          await LocationSharingService.stop(supabase);
        } catch (error) {
          locationStopError = error;
        }
        await loadProfile();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Juftlik o‘zaro rozilik bilan uzildi. '
                'Joylashuv xizmatini to‘xtatish holatini tekshiring.',
              ),
            ),
          );
          if (locationStopError != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Juftlik uzildi, ammo joylashuv xizmati to‘liq '
                  'to‘xtamadi: $locationStopError',
                ),
              ),
            );
          }
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('So‘rov yuborildi. Juftingiz tasdig‘i kutilmoqda.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Juftlikni uzish so‘rovi amalga oshmadi: $error'),
          ),
        );
      }
    }
  }

  void _selectTab(int index) {
    if (index == selectedIndex) return;
    setState(() {
      _tabHistory.add(selectedIndex);
      selectedIndex = index;
    });
  }

  void _handleBack() {
    if (_tabHistory.isEmpty) {
      setState(() => selectedIndex = 0);
      return;
    }
    setState(() => selectedIndex = _tabHistory.removeLast());
  }

  void _showNotifications() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Bildirishnomalar tez orada qo‘shiladi.')),
    );
  }

  Widget avatar({double radius = 25}) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFE7DDFB),
      backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl!) : null,
      child: avatarUrl == null
          ? const Icon(Icons.person_rounded, size: 70, color: purple)
          : null,
    );
  }

  Widget sectionTitle(String title, String subtitle) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: theme.colorScheme.onSurface,
            fontSize: 25,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: TextStyle(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
            fontSize: 14,
          ),
        ),
      ],
    );
  }

  Widget featureCard(
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    final theme = Theme.of(context);
    return AnimatedScale(
      duration: const Duration(milliseconds: 220),
      scale: 1,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    theme.colorScheme.surface.withValues(alpha: 0.92),
                    theme.colorScheme.surface.withValues(alpha: 0.76),
                  ],
                ),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.15),
                    blurRadius: 22,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(icon, color: color, size: 25),
                  ),
                  const SizedBox(height: 15),
                  Text(
                    title,
                    style: TextStyle(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.62,
                      ),
                      fontSize: 12,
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

  Widget homePage() {
    final name = profile?['display_name'] ?? 'Do‘stim';
    final emoji = profile?['emoji_status'] ?? '😊';
    final partnerName = partnerProfile?['display_name'] ?? 'Juftingiz';
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'TOGETHER',
                      style: TextStyle(
                        color: purple,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 3,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Salom, $name $emoji',
                      style: TextStyle(
                        color: darkText,
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Sizning kichik olamingiz shu yerdan boshlanadi.',
                      style: TextStyle(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.62,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => _selectTab(5),
                child: avatar(radius: 27),
              ),
            ],
          ),

          const SizedBox(height: 28),
          _connectionCard(partnerName),
          const SizedBox(height: 24),
          sectionTitle('Sizning olamingiz', 'Eng muhim lahzalar bir joyda.'),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 11,
            mainAxisSpacing: 11,
            childAspectRatio: 1.35,
            children: [
              featureCard(
                'Suhbat',
                'Birga suhbatlashing',
                Icons.chat_bubble_rounded,
                TogetherColors.primary,
                () => _selectTab(1),
              ),
              featureCard(
                'Joylashuv',
                'Rozilik bilan ulashing',
                Icons.location_on_rounded,
                const Color(0xFF78B99D),
                () => _selectTab(2),
              ),
              featureCard(
                'Eslatmalar',
                'Fikrlaringizni yozib boring',
                Icons.calendar_month_rounded,
                const Color(0xFF9A82D8),
                () => _selectTab(4),
              ),
              featureCard(
                'Galereya',
                'Birgalikdagi suratlar',
                Icons.photo_library_rounded,
                const Color(0xFFD58AA8),
                () => _selectTab(3),
              ),
              featureCard(
                'Xotiralar',
                'Sevimli lahzalarni saqlang',
                Icons.auto_awesome_rounded,
                const Color(0xFFE2A9B7),
                () => _selectTab(3),
              ),
              featureCard(
                'Sozlamalar',
                'Ilova sozlamalari',
                Icons.settings_rounded,
                const Color(0xFF9A8DB6),
                () => _selectTab(6),
              ),
            ],
          ),

          const SizedBox(height: 25),

          if (coupleId == null)
            InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const PairingScreen(),
                  ),
                ).then((_) => loadProfile());
              },
              borderRadius: BorderRadius.circular(15),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.people_alt_rounded, color: purple, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'Juftingizni ulang',
                      style: TextStyle(
                        color: purple,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _connectionCard(String partnerName) {
    final theme = Theme.of(context);
    final isPaired = coupleId != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.45)),
        boxShadow: [
          BoxShadow(
            color: TogetherColors.primary.withValues(alpha: 0.07),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          avatar(radius: 23),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                children: [
                  Icon(
                    Icons.favorite_rounded,
                    color: TogetherColors.primary,
                    size: 19,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isPaired ? 'Ulangan' : 'Birgalikdagi makon',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.62,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          CircleAvatar(
            radius: 23,
            backgroundColor: TogetherColors.primary.withValues(alpha: 0.12),
            backgroundImage: partnerAvatarUrl == null
                ? null
                : NetworkImage(partnerAvatarUrl!),
            child: partnerAvatarUrl == null
                ? Icon(
                    isPaired
                        ? Icons.person_rounded
                        : Icons.person_add_alt_1_rounded,
                    color: TogetherColors.primary,
                  )
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isPaired ? partnerName : 'Hali ulanmagan',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (!isPaired)
            IconButton(
              tooltip: 'Juftingizni ulang',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PairingScreen()),
              ).then((_) => loadProfile()),
              icon: const Icon(Icons.arrow_forward_rounded),
            ),
        ],
      ),
    );
  }

  void showComingSoon(String title) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$title tez orada qo‘shiladi.')));
  }

  Widget placeholderPage(String title, String subtitle, IconData icon) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 105,
              height: 105,
              decoration: BoxDecoration(
                color: lightPurple,
                borderRadius: BorderRadius.circular(32),
              ),
              child: Icon(icon, color: purple, size: 50),
            ),
            const SizedBox(height: 25),
            Text(
              title,
              style: TextStyle(
                color: darkText,
                fontSize: 27,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.62),
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Tez orada qo‘shiladi ✨',
              style: TextStyle(color: purple, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget profilePage() {
    final theme = Theme.of(context);
    final name = profile?['display_name'] ?? '';
    final bio = profile?['bio'] ?? '';
    final phone = profile?['phone_number'] ?? '';
    final emoji = profile?['emoji_status'] ?? '😊';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 35, 24, 120),
      child: Column(
        children: [
          avatar(radius: 65),
          const SizedBox(height: 18),
          Text(
            '$emoji  $name',
            style: TextStyle(
              color: theme.colorScheme.onSurface,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            supabase.auth.currentUser?.email ?? '',
            style: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            bio,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
            ),
          ),
          if (phone.toString().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('☎  $phone'),
          ],
          if (coupleId != null) ...[
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _managePairDisconnect,
                icon: const Icon(Icons.link_off_rounded),
                label: const Text('Vaqtincha juftlikni uzish'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
              ),
            ),
            Text(
              'Ulanish faqat ikkalangiz tasdiqlagandan keyin uziladi.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            height: 53,
            child: FilledButton.icon(
              onPressed: editProfile,
              icon: const Icon(Icons.edit_rounded),
              label: const Text('Profilni tahrirlash'),
              style: FilledButton.styleFrom(
                backgroundColor: purple,
                foregroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Card(
            child: SwitchListTile(
              secondary: Icon(
                widget.darkModeEnabled
                    ? Icons.dark_mode_rounded
                    : Icons.light_mode_rounded,
                color: purple,
              ),
              title: const Text('Qorong‘i rejim'),
              subtitle: const Text('Ilovaning qorong‘i ko‘rinishini yoqish'),
              value: widget.darkModeEnabled,
              onChanged: widget.onDarkModeChanged,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 53,
            child: OutlinedButton.icon(
              onPressed: () async {
                try {
                  await LocationSharingService.stop(supabase);
                } catch (error) {
                  if (mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(error.toString())));
                  }
                }
                await supabase.auth.signOut();
              },
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Chiqish'),
            ),
          ),
        ],
      ),
    );
  }

  Widget glassNavbar() {
    final theme = Theme.of(context);
    final icons = [
      Icons.home_rounded,
      Icons.chat_bubble_rounded,
      Icons.map_rounded,
      Icons.photo_library_rounded,
      Icons.sticky_note_2_rounded,
      Icons.person_rounded,
      Icons.settings_rounded,
    ];

    final labels = [
      'Bosh sahifa',
      'Suhbat',
      'Xarita',
      'Xotiralar',
      'Eslatmalar',
      'Profil',
      'Sozlamalar',
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: purple.withValues(alpha: 0.14),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: List.generate(icons.length, (index) {
                final selected = selectedIndex == index;

                return Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _selectTab(index);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 2,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? purple.withValues(alpha: 0.16)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: selected
                                  ? theme.colorScheme.surface
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(
                              icons[index],
                              color: selected
                                  ? purple
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.55,
                                    ),
                              size: 23,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            labels[index],
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: selected
                                  ? purple
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.62,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: purple)),
      );
    }

    if (error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(25),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Profilni yuklashda xatolik'),
                Text(error!, textAlign: TextAlign.center),
                const SizedBox(height: 15),
                ElevatedButton(
                  onPressed: () {
                    setState(() => loading = true);
                    loadProfile();
                  },
                  child: const Text('Qayta urinish'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final pages = <Widget>[
      TogetherV3Home(
        isDarkMode: widget.darkModeEnabled,
        onDarkModeChanged: widget.onDarkModeChanged,
        onNotificationTap: _showNotifications,
        onPairingTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PairingScreen()),
          ).then((_) => loadProfile());
        },
        onProfileTap: () => _selectTab(5),
        onChatTap: () => _selectTab(1),
        onMemoriesTap: () => _selectTab(3),
        onDiaryTap: () => _selectTab(4),
        onNotesTap: () => _selectTab(4),
        onLocationTap: () => _selectTab(2),
        onSettingsTap: () => _selectTab(6),
        isLoading: loading,
        error: error,
        onRetry: () {
          setState(() => loading = true);
          loadProfile();
        },
        userName: profile?['display_name']?.toString() ?? 'Do\u2019stim',
        userEmoji: profile?['emoji_status']?.toString() ?? '\u{1F60A}',
        avatarUrl: avatarUrl,
        partnerName: partnerProfile?['display_name']?.toString() ?? 'Juftingiz',
        partnerAvatarUrl: partnerAvatarUrl,
        isPaired: coupleId != null,
        coupleId: coupleId,
        partnerOnline: partnerOnline,
        unreadNotificationCount: _unreadNotificationCount,
        // Days since the pair was created (not since the account was made).
        togetherDays: coupleId != null && coupleCreatedAt != null
            ? DateTime.now().difference(coupleCreatedAt!).inDays
            : 0,
      ),
      // The ValueKey recreates the chat when the pair changes (for example
      // right after pairing), so it never keeps listening to an old pair.
      TogetherV3Chat(
        key: ValueKey('chat-${coupleId ?? 'unpaired'}'),
        isActive: selectedIndex == 1,
        onBack: _handleBack,
        coupleId: coupleId ?? '',
        partnerId: partnerProfile?['id']?.toString() ?? '',
        partnerName: partnerProfile?['display_name']?.toString() ?? 'Juftingiz',
        partnerAvatarUrl: partnerAvatarUrl ?? '',
        partnerOnline: partnerOnline,
        currentUserId: supabase.auth.currentUser?.id ?? '',
      ),
      LocationScreen(
        client: supabase,
        coupleId: coupleId,
        userId: supabase.auth.currentUser?.id,
        userName: profile?['display_name']?.toString().trim().isNotEmpty == true
            ? profile!['display_name'].toString()
            : 'Men',
        partnerName:
            partnerProfile?['display_name']?.toString().trim().isNotEmpty ==
                true
            ? partnerProfile!['display_name'].toString()
            : 'Juftingiz',
        userAvatarPath: profile?['avatar_path']?.toString(),
        partnerUserId: partnerProfile?['id']?.toString(),
        partnerAvatarPath: partnerProfile?['avatar_path']?.toString(),
      ),
      TogetherV3Memories(
        key: ValueKey('memories-${coupleId ?? 'unpaired'}'),
        onBack: _handleBack,
        coupleId: coupleId ?? '',
        currentUserId: supabase.auth.currentUser?.id ?? '',
        partnerId: partnerProfile?['id']?.toString() ?? '',
        partnerName: partnerProfile?['display_name']?.toString() ?? 'Juftingiz',
      ),
      NotesScreen(
        key: ValueKey('notes-${coupleId ?? 'unpaired'}'),
        onBack: _handleBack,
      ),
      ProfileV3Screen(
        onBack: () => _selectTab(0),
        onEditProfile: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => EditProfileV3Screen(
                onBack: () => Navigator.pop(context),
                onSave: (data) async {
                  try {
                    final user = supabase.auth.currentUser!;
                    final updateData = <String, dynamic>{
                      'display_name': data['display_name'],
                      'bio': data['bio'],
                      'phone_number': data['phone_number'],
                      'emoji_status': data['emoji_status'],
                      'updated_at': DateTime.now().toUtc().toIso8601String(),
                    };
                    if (data['avatar_changed'] == true) {
                      updateData['avatar_path'] = data['avatar_path'];
                    }
                    // The profile row already exists (loadProfile creates it),
                    // so a plain UPDATE is enough. It only touches columns the
                    // database allows users to update.
                    await supabase
                        .from('profiles')
                        .update(updateData)
                        .eq('id', user.id);
                    if (!context.mounted) return;
                    Navigator.pop(context, true);
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Profil saqlanmadi: $e')),
                    );
                  }
                },
                onCancel: () => Navigator.pop(context),
                initialProfile: profile ?? {},
                currentAvatarUrl: avatarUrl,
                isLoading: false,
              ),
            ),
          ).then((saved) {
            if (saved == true) loadProfile();
          });
        },
        onSignOut: () async {
          try {
            await LocationSharingService.stop(supabase);
          } catch (_) {}
          await supabase.auth.signOut();
        },
        onDisconnect: _managePairDisconnect,
        onPair: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PairingScreen()),
          ).then((_) => loadProfile());
        },
        onDarkModeChanged: widget.onDarkModeChanged,
        profile: profile,
        partnerProfile: partnerProfile,
        isPaired: coupleId != null,
        coupleId: coupleId,
        coupleCreatedAt: coupleCreatedAt,
        avatarUrl: avatarUrl,
        partnerAvatarUrl: partnerAvatarUrl,
        isLoading: loading,
        error: error,
        onRefresh: () {
          setState(() => loading = true);
          loadProfile();
        },
        isDarkMode: widget.darkModeEnabled,
      ),
      SettingsV3Screen(
        themeController: widget.themeController,
        onThemeChanged: (_) {
          // SettingsV3Screen already saved the mode on the shared controller;
          // TogetherApp listens to it and rebuilds MaterialApp. Calling
          // onDarkModeChanged here would turn "system" into light/dark.
        },
        isDarkMode: widget.darkModeEnabled,
        onSignOut: () async {
          try {
            await LocationSharingService.stop(supabase);
          } catch (_) {}
          await supabase.auth.signOut();
        },
        onDisconnect: _managePairDisconnect,
        onPairing: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PairingScreen()),
          ).then((_) => loadProfile());
        },
        isPaired: coupleId != null,
        isLoading: loading,
        onRefresh: () {
          setState(() => loading = true);
          loadProfile();
        },
        onLocationSharingTap: () => _selectTab(2),
        locationSharingActive: locationSharingActive,
        onNotificationPreferenceChanged: (key, value) {
          // Notification preferences are stored device-locally in SharedPreferences
          // by SettingsV3Screen. No server-side notification preference API exists.
        },
      ),
    ];

    final theme = Theme.of(context);
    return PopScope(
      canPop: selectedIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && selectedIndex != 0) _handleBack();
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        extendBody: true,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                theme.scaffoldBackgroundColor,
                theme.colorScheme.surface,
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: -70,
                right: -30,
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: purple.withValues(
                      alpha: theme.brightness == Brightness.dark ? 0.1 : 0.22,
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 80,
                left: -40,
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFE8C7E7).withValues(
                      alpha: theme.brightness == Brightness.dark ? 0.06 : 0.16,
                    ),
                  ),
                ),
              ),
              SafeArea(
                bottom: false,
                child: IndexedStack(index: selectedIndex, children: pages),
              ),
            ],
          ),
        ),
        bottomNavigationBar: glassNavbar(),
      ),
    );
  }
}

// PairingScreen moved to lib/pairing_screen.dart
class ProfileScreen extends StatefulWidget {
  final String initialName;
  final String initialBio;
  final String initialPhone;
  final String initialEmoji;
  final String? initialAvatarPath;

  const ProfileScreen({
    super.key,
    required this.initialName,
    required this.initialBio,
    required this.initialPhone,
    required this.initialEmoji,
    this.initialAvatarPath,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late TextEditingController nameController;
  late TextEditingController bioController;
  late TextEditingController phoneController;
  final picker = ImagePicker();
  late String selectedEmoji;
  String? avatarPath;
  String? avatarUrl;
  bool saving = false;
  bool uploading = false;
  final emojis = [
    '😊',
    '🥰',
    '❤️',
    '😍',
    '😴',
    '😂',
    '🥺',
    '😎',
    '🤔',
    '😭',
    '🔥',
    '🌸',
    '✨',
    '💗',
    '🫶',
    '🌙',
  ];
  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.initialName);
    bioController = TextEditingController(text: widget.initialBio);
    phoneController = TextEditingController(text: widget.initialPhone);

    selectedEmoji = emojis.contains(widget.initialEmoji)
        ? widget.initialEmoji
        : '😊';

    avatarPath = widget.initialAvatarPath;

    loadAvatar();
  }

  Future<void> loadAvatar() async {
    if (avatarPath == null) return;
    try {
      final url = await supabase.storage
          .from('avatars')
          .createSignedUrl(avatarPath!, 3600);

      if (mounted) {
        setState(() => avatarUrl = url);
      }
    } catch (_) {}
  }

  Future<void> pickAvatar(ImageSource source) async {
    try {
      final image = await picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1200,
      );
      if (image == null) return;

      setState(() => uploading = true);

      final user = supabase.auth.currentUser!;
      final extension = image.name.split('.').last.toLowerCase();

      final ext = ['jpg', 'jpeg', 'png', 'webp'].contains(extension)
          ? extension
          : 'jpg';

      final contentType = ext == 'png'
          ? 'image/png'
          : ext == 'webp'
          ? 'image/webp'
          : 'image/jpeg';

      final timestamp = DateTime.now().millisecondsSinceEpoch;

      final path = '${user.id}/avatar_$timestamp.$ext';
      final bytes = await image.readAsBytes();

      await supabase.storage
          .from('avatars')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );
      final url = await supabase.storage
          .from('avatars')
          .createSignedUrl(path, 3600);

      if (!mounted) return;

      setState(() {
        avatarPath = path;
        avatarUrl = url;
        uploading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => uploading = false);

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Rasmda xatolik: $e')));
    }
  }

  void showPhotoOptions() {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Galereyadan tanlash'),
                onTap: () {
                  Navigator.pop(context);
                  pickAvatar(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Suratga olish'),
                onTap: () {
                  Navigator.pop(context);
                  pickAvatar(ImageSource.camera);
                },
              ),
              if (avatarPath != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Joriy suratni olib tashlash'),
                  onTap: () {
                    Navigator.pop(context);
                    setState(() {
                      avatarPath = null;
                      avatarUrl = null;
                    });
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> saveProfile() async {
    final name = nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Ismingizni kiriting')));
      return;
    }

    setState(() => saving = true);

    try {
      final user = supabase.auth.currentUser!;

      await supabase.from('profiles').upsert({
        'id': user.id,
        'display_name': name,
        'bio': bioController.text.trim(),
        'phone_number': phoneController.text.trim(),
        'emoji_status': selectedEmoji,
        'avatar_path': avatarPath,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });

      if (!mounted) return;

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Saqlashda xatolik: $e')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    bioController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Profilni tahrirlash')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            GestureDetector(
              onTap: uploading ? null : showPhotoOptions,
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  CircleAvatar(
                    radius: 65,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    backgroundImage: avatarUrl != null
                        ? NetworkImage(avatarUrl!)
                        : null,
                    child: uploading
                        ? const CircularProgressIndicator()
                        : avatarUrl == null
                        ? const Icon(Icons.person, size: 70, color: purple)
                        : null,
                  ),
                  const CircleAvatar(
                    radius: 20,
                    backgroundColor: purple,
                    child: Icon(
                      Icons.camera_alt,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text('Suratni o‘zgartirish uchun bosing'),
            const SizedBox(height: 28),
            TextField(
              controller: nameController,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'Ismingiz',
                prefixIcon: Icon(Icons.person_outline),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              maxLength: 20,
              decoration: const InputDecoration(
                labelText: 'Telefon raqami',
                hintText: '+998 90 123 45 67',
                prefixIcon: Icon(Icons.phone),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: bioController,
              maxLength: 150,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Men haqimda',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),

            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Kayfiyatim',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 12),

            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: emojis.map((emoji) {
                final selected = selectedEmoji == emoji;

                return GestureDetector(
                  onTap: () {
                    setState(() => selectedEmoji = emoji);
                  },
                  child: Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? purple.withValues(alpha: 0.2)
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? purple
                            : theme.colorScheme.outlineVariant,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 25)),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 30),

            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: saving || uploading ? null : saveProfile,
                child: saving
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Profilni saqlash'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
// class PairingScreen extends StatelessWidget {
//   const PairingScreen({super.key});

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         title: const Text('Connect your person'),
//         backgroundColor: purple,
//       ),
//       body: const Center(
//         child: Text(
//           'Pairing page is ready!',
//           style: TextStyle(fontSize: 20),
//         ),
//       ),
//     );
//   }
// }
