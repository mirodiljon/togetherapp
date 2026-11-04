import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

import 'pairing_screen.dart';
import 'chat_screen.dart';
import 'memories_screen.dart';
import 'notes_screen.dart';

const supabaseUrl = 'https://nthwhpkeoexepzcvvlki.supabase.co';
const supabaseKey = 'sb_publishable_594r2otVvxWvYPpIkzZW2g_5Ouar_Cg';

const purple = Color(0xFF9B87D4);
final supabase = Supabase.instance.client;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);

  runApp(const TogetherApp());
}

class TogetherApp extends StatelessWidget {
  const TogetherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Together',
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Inter',
        colorScheme: ColorScheme.fromSeed(
          seedColor: purple,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF8F7FC),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.72),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.8)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.9)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: purple, width: 1.6),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'Inter',
        scaffoldBackgroundColor: const Color(0xFF14131B),
        colorScheme: ColorScheme.fromSeed(
          seedColor: purple,
          brightness: Brightness.dark,
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (supabase.auth.currentSession != null) {
          return const HomeScreen();
        }
        return const AuthScreen();
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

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

  Future<void> submit() async {
    final userEmail = email.text.trim();
    final userPassword = password.text;

    if (isRegister && name.text.trim().isEmpty) {
      showMessage('Ismingizni kiriting.');
      return;
    }

    if (!userEmail.contains('@')) {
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
    } on AuthException catch (e) {
      if (mounted) showMessage(e.message);
    } catch (e) {
      if (mounted) showMessage('Xatolik: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF8F7FC), Color(0xFFF1EEFF), Color(0xFFEDE5FF)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(26),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.38),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.7),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: purple.withValues(alpha: 0.12),
                            blurRadius: 30,
                            offset: const Offset(0, 16),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 86,
                            height: 86,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFBAA7F7), Color(0xFF8F7AD8)],
                              ),
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(
                                  color: purple.withValues(alpha: 0.25),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.favorite_rounded,
                              color: Colors.white,
                              size: 42,
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'Together',
                            style: TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF403653),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isRegister ? 'Create your account' : 'Welcome back',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: purple.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.lock_open_rounded,
                                  size: 16,
                                  color: purple,
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  'Full free • all features unlocked',
                                  style: TextStyle(
                                    color: Color(0xFF4F3E75),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.52),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.7),
                              width: 1.2,
                            ),
                          ),
                          child: Column(
                            children: [
                              if (isRegister) ...[
                                TextField(
                                  controller: name,
                                  decoration: const InputDecoration(
                                    labelText: 'Your name',
                                    prefixIcon: Icon(Icons.person_outline),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],

                              TextField(
                                controller: email,
                                keyboardType: TextInputType.emailAddress,
                                decoration: const InputDecoration(
                                  labelText: 'Email',
                                  prefixIcon: Icon(Icons.email_outlined),
                                ),
                              ),
                              const SizedBox(height: 14),

                              TextField(
                                controller: password,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  labelText: 'Password',
                                  prefixIcon: Icon(Icons.lock_outline),
                                ),
                              ),

                              if (isRegister) ...[
                                const SizedBox(height: 14),
                                TextField(
                                  controller: confirmPassword,
                                  obscureText: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Confirm password',
                                    prefixIcon: Icon(Icons.lock_outline),
                                  ),
                                ),
                              ],

                              const SizedBox(height: 24),

                              SizedBox(
                                width: double.infinity,
                                height: 56,
                                child: FilledButton(
                                  onPressed: loading ? null : submit,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: purple,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    elevation: 0,
                                  ),
                                  child: loading
                                      ? const CircularProgressIndicator(
                                          color: Colors.white,
                                        )
                                      : Text(
                                          isRegister
                                              ? 'Create Account'
                                              : 'Login',
                                        ),
                                ),
                              ),

                              const SizedBox(height: 14),

                              TextButton(
                                onPressed: loading
                                    ? null
                                    : () {
                                        setState(() {
                                          isRegister = !isRegister;
                                        });
                                      },
                                child: Text(
                                  isRegister
                                      ? 'Already have an account? Login'
                                      : 'Create a new account',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? profile;
  String? avatarUrl;
  bool loading = true;
  String? error;
  int selectedIndex = 0;

  final Color darkText = const Color(0xFF302746);
  final Color lightPurple = const Color(0xFFF0EAFE);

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

      if (!mounted) return;

      setState(() {
        profile = result;
        avatarUrl = url;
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

  Widget avatar({double radius = 25}) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFE7DDFB),
      backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl!) : null,
      child: avatarUrl == null
          ? Icon(Icons.person_rounded, color: purple, size: radius)
          : null,
    );
  }

  Widget sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: darkText,
            fontSize: 25,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(color: Colors.black54, fontSize: 14),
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
                    Colors.white.withValues(alpha: 0.76),
                    Colors.white.withValues(alpha: 0.56),
                  ],
                ),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.72),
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
                      color: darkText,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.black54, fontSize: 12),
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
    final name = profile?['display_name'] ?? 'Friend';
    final emoji = profile?['emoji_status'] ?? '😊';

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
                      'Hello, $name $emoji',
                      style: TextStyle(
                        color: darkText,
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Your little world starts here.',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => setState(() => selectedIndex = 4),
                child: avatar(radius: 27),
              ),
            ],
          ),

          const SizedBox(height: 28),

          // Main Together card
          ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(23),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFB9A9F1), Color(0xFF8F7AD8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.38),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: purple.withValues(alpha: 0.22),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.favorite_rounded,
                      color: Colors.white,
                      size: 35,
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Your shared world',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'A special space for two people.',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.38),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.people_alt_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Connect your person',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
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

          const SizedBox(height: 30),

          sectionTitle('Your space', 'Everything important in one place.'),

          const SizedBox(height: 18),

          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 13,
            mainAxisSpacing: 13,
            childAspectRatio: 1.12,
            children: [
              featureCard(
                'Chat',
                'Talk together',
                Icons.chat_bubble_rounded,
                const Color(0xFF9B87D4),
                () => setState(() => selectedIndex = 1),
              ),
              featureCard(
                'Memories',
                'Save moments',
                Icons.photo_library_rounded,
                const Color(0xFFE99AB8),
                () => setState(() => selectedIndex = 2),
              ),
              featureCard(
                'Notes',
                'Little reminders',
                Icons.sticky_note_2_rounded,
                const Color(0xFFE5B76D),
                () => setState(() => selectedIndex = 3),
              ),
              featureCard(
                'Location',
                'Share with consent',
                Icons.location_on_rounded,
                const Color(0xFF79B9A2),
                () => showComingSoon('Location'),
              ),
            ],
          ),

          const SizedBox(height: 25),

          InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const PairingScreen()),
              );
            },
            borderRadius: BorderRadius.circular(15),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.people_alt_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 8),
                  Text(
                    'Connect your person',
                    style: TextStyle(
                      color: Colors.white,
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

  void showComingSoon(String title) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$title is coming soon!')));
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
              style: const TextStyle(color: Colors.black54, fontSize: 15),
            ),
            const SizedBox(height: 20),
            const Text(
              'Coming soon ✨',
              style: TextStyle(color: purple, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget profilePage() {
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
              color: darkText,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            supabase.auth.currentUser?.email ?? '',
            style: const TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 12),
          Text(
            bio,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54),
          ),
          if (phone.toString().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('☎  $phone'),
          ],
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            height: 53,
            child: FilledButton.icon(
              onPressed: editProfile,
              icon: const Icon(Icons.edit_rounded),
              label: const Text('Edit Profile'),
              style: FilledButton.styleFrom(
                backgroundColor: purple,
                foregroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 53,
            child: OutlinedButton.icon(
              onPressed: () async {
                await supabase.auth.signOut();
              },
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Log out'),
            ),
          ),
        ],
      ),
    );
  }

  Widget glassNavbar() {
    final icons = [
      Icons.home_rounded,
      Icons.chat_bubble_rounded,
      Icons.photo_library_rounded,
      Icons.sticky_note_2_rounded,
      Icons.person_rounded,
    ];

    final labels = ['Home', 'Chat', 'Memories', 'Notes', 'Profile'];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.52),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.8),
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
                      setState(() => selectedIndex = index);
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
                                  ? Colors.white.withValues(alpha: 0.72)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(
                              icons[index],
                              color: selected ? purple : Colors.black45,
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
                              color: selected ? purple : Colors.black54,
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
                const Text('Profile loading error'),
                Text(error!, textAlign: TextAlign.center),
                const SizedBox(height: 15),
                ElevatedButton(
                  onPressed: () {
                    setState(() => loading = true);
                    loadProfile();
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final pages = [
      homePage(),
      const ChatScreen(),
      const MemoriesScreen(),
      const NotesScreen(),
      profilePage(),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF8F7FC),
      extendBody: true,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFF8F7FC), Color(0xFFF3F0FF)],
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
                  color: const Color(0xFFB9A8F3).withValues(alpha: 0.35),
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
                  color: const Color(0xFFE8C7E7).withValues(alpha: 0.22),
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 420),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position:
                          Tween<Offset>(
                                begin: const Offset(0.08, 0),
                                end: Offset.zero,
                              )
                              .chain(CurveTween(curve: Curves.easeOutCubic))
                              .animate(animation),
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.97, end: 1)
                            .chain(CurveTween(curve: Curves.easeOutCubic))
                            .animate(animation),
                        child: child,
                      ),
                    ),
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey<int>(selectedIndex),
                  child: pages[selectedIndex],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: glassNavbar(),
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
          .showSnackBar(SnackBar(content: Text('Image error: $e')));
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
                title: const Text('Choose from gallery'),
                onTap: () {
                  Navigator.pop(context);
                  pickAvatar(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Take a photo'),
                onTap: () {
                  Navigator.pop(context);
                  pickAvatar(ImageSource.camera);
                },
              ),
              if (avatarPath != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Remove current photo'),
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
          .showSnackBar(const SnackBar(content: Text('Enter your name')));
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
          .showSnackBar(SnackBar(content: Text('Save error: $e')));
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
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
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
                    backgroundColor: const Color(0xFFECE5FA),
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
            const Text('Tap photo to change'),
            const SizedBox(height: 28),
            TextField(
              controller: nameController,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'Your name',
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
                labelText: 'Phone number',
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
                labelText: 'About me',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),

            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'My mood',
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
                          ? const Color(0xFFE6DDF8)
                          : const Color(0xFFF5F2FA),
                      borderRadius: BorderRadius.circular(14),
                      border: selected
                          ? Border.all(color: purple, width: 2)
                          : null,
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
                    : const Text('Save Profile'),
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
