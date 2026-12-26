import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_glass.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/glass_text_field.dart';

/// Where the links in Supabase's emails bring the person back to.
/// In a browser that is the page itself.
final authRedirectUrl = kIsWeb
    ? '${Uri.base.origin}${Uri.base.path}'
    : 'together://login-callback';

const minPasswordLength = 8;

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// What the sign-in form needs. Tests replace it.
abstract interface class AuthApi {
  /// Returns false when the address must be confirmed first.
  Future<bool> signUp(String name, String email, String password);
  Future<void> signIn(String email, String password);
  Future<void> sendResetLink(String email);
  Future<void> changePassword(String password);
}

class SupabaseAuthApi implements AuthApi {
  const SupabaseAuthApi(this._client);

  final SupabaseClient _client;

  @override
  Future<bool> signUp(String name, String email, String password) async {
    final result = await _client.auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: authRedirectUrl,
      data: {'display_name': name},
    );
    return result.session != null;
  }

  @override
  Future<void> signIn(String email, String password) =>
      _client.auth.signInWithPassword(email: email, password: password);

  @override
  Future<void> sendResetLink(String email) =>
      _client.auth.resetPasswordForEmail(email, redirectTo: authRedirectUrl);

  @override
  Future<void> changePassword(String password) =>
      _client.auth.updateUser(UserAttributes(password: password));
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.api,
    this.initialIsRegister = false,
  });

  final AuthApi api;
  final bool initialIsRegister;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  late bool _isRegister = widget.initialIsRegister;
  bool _busy = false;
  bool _hidePassword = true;
  bool _submitted = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _show(String text, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = isError;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) _show(friendlyError(context, error), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;
    await _run(() async {
      final email = _email.text.trim();
      if (!_isRegister) {
        await widget.api.signIn(email, _password.text);
      } else if (!await widget.api.signUp(
        _name.text.trim(),
        email,
        _password.text,
      )) {
        if (!mounted) return;
        setState(() {
          _isRegister = false;
          _submitted = false;
        });
        _show(
          tr(
            context,
            uz:
                'Emailingizga havola yubordik. Uni oching, keyin shu yerda '
                'kiring.',
            en: 'We sent you a link. Open it, then sign in here.',
          ),
        );
        return;
      }
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  Future<void> _reset() async {
    if (_busy) return;
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      _show(
        tr(
          context,
          uz: 'Avval email manzilingizni yozing.',
          en: 'Enter your email address first.',
        ),
        isError: true,
      );
      return;
    }
    await _run(() async {
      await widget.api.sendResetLink(email);
      if (!mounted) return;
      _show(
        tr(
          context,
          uz:
              'Shu manzilda akkaunt bo‘lsa, parolni yangilash havolasi '
              'boradi. Uni shu telefonda oching.',
          en:
              'If this address has an account, a reset link is on its way. '
              'Open it on this phone.',
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final title = _isRegister
        ? tr(context, uz: 'Hisob yaratish', en: 'Create account')
        : tr(context, uz: 'Kirish', en: 'Sign in');

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: GlassCard(
                radius: TogetherGlass.radiusLarge,
                child: AutofillGroup(
                  child: Form(
                    key: _formKey,
                    autovalidateMode: _submitted
                        ? AutovalidateMode.onUserInteraction
                        : AutovalidateMode.disabled,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _isRegister
                              ? tr(
                                  context,
                                  uz: 'Faqat ikkingiz uchun joy ochamiz.',
                                  en: 'Let’s open a place for just you two.',
                                )
                              : tr(
                                  context,
                                  uz: 'Xush kelibsiz!',
                                  en: 'Welcome back!',
                                ),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 20),
                        if (_isRegister) ...[
                          GlassTextField(
                            controller: _name,
                            label: tr(context, uz: 'Ismingiz', en: 'Your name'),
                            prefixIcon: const Icon(Icons.person_outline),
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.name],
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(120),
                            ],
                            enabled: !_busy,
                            validator: (value) => (value ?? '').trim().isEmpty
                                ? tr(
                                    context,
                                    uz: 'Ismingizni yozing.',
                                    en: 'Enter your name.',
                                  )
                                : null,
                          ),
                          const SizedBox(height: 14),
                        ],
                        GlassTextField(
                          controller: _email,
                          label: tr(context, uz: 'Email', en: 'Email'),
                          prefixIcon: const Icon(Icons.mail_outline),
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          autocorrect: false,
                          enableSuggestions: false,
                          enabled: !_busy,
                          validator: (value) =>
                              _emailPattern.hasMatch((value ?? '').trim())
                              ? null
                              : tr(
                                  context,
                                  uz: 'Email manzilini tekshiring.',
                                  en: 'Check the email address.',
                                ),
                        ),
                        const SizedBox(height: 14),
                        PasswordField(
                          controller: _password,
                          label: tr(context, uz: 'Parol', en: 'Password'),
                          isNew: _isRegister,
                          enabled: !_busy,
                          hidden: _hidePassword,
                          onToggle: () =>
                              setState(() => _hidePassword = !_hidePassword),
                          onSubmitted: (_) => _submit(),
                        ),
                        if (!_isRegister)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _busy ? null : _reset,
                              child: Text(
                                tr(
                                  context,
                                  uz: 'Parolni unutdingizmi?',
                                  en: 'Forgot your password?',
                                ),
                              ),
                            ),
                          )
                        else
                          const SizedBox(height: 14),
                        if (_message case final message?) ...[
                          AuthNotice(text: message, isError: _messageIsError),
                          const SizedBox(height: 14),
                        ],
                        GlassButton(
                          size: GlassButtonSize.large,
                          expanded: true,
                          isLoading: _busy,
                          onPressed: _submit,
                          child: Text(title),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                  _isRegister = !_isRegister;
                                  _submitted = false;
                                  _message = null;
                                }),
                          child: Text(
                            _isRegister
                                ? tr(
                                    context,
                                    uz: 'Hisobingiz bormi? Kiring',
                                    en: 'Already have an account? Sign in',
                                  )
                                : tr(
                                    context,
                                    uz: 'Hisobingiz yo‘qmi? Yarating',
                                    en: 'No account yet? Create one',
                                  ),
                            style: TextStyle(
                              color: isDark
                                  ? TogetherColors.secondary
                                  : const Color(0xFF6F59BF),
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
        ),
      ),
    );
  }
}

/// The page behind the "reset your password" link and behind the settings.
/// Without it the link would sign the person in and leave them with the
/// password they forgot.
class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key, required this.api, required this.onDone});

  final AuthApi api;
  final VoidCallback onDone;

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.changePassword(_password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(context, uz: 'Yangi parol saqlandi.', en: 'Password changed.'),
          ),
        ),
      );
      widget.onDone();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyError(context, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, uz: 'Yangi parol', en: 'New password')),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr(
                    context,
                    uz: 'Akkauntingiz uchun yangi parol tanlang.',
                    en: 'Choose a new password for your account.',
                  ),
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 20),
                PasswordField(
                  controller: _password,
                  label: tr(context, uz: 'Yangi parol', en: 'New password'),
                  isNew: true,
                  enabled: !_busy,
                  hidden: _hidden,
                  onToggle: () => setState(() => _hidden = !_hidden),
                  onSubmitted: (_) => _save(),
                ),
                const SizedBox(height: 16),
                if (_error case final error?) ...[
                  AuthNotice(text: error, isError: true),
                  const SizedBox(height: 16),
                ],
                GlassButton(
                  size: GlassButtonSize.large,
                  expanded: true,
                  isLoading: _busy,
                  onPressed: _save,
                  child: Text(tr(context, uz: 'Saqlash', en: 'Save')),
                ),
                TextButton(
                  onPressed: _busy ? null : widget.onDone,
                  child: Text(tr(context, uz: 'Hozir emas', en: 'Not now')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PasswordField extends StatelessWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.isNew,
    required this.enabled,
    required this.hidden,
    required this.onToggle,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;

  /// A new password must be long enough. An old one is whatever it is.
  final bool isNew;
  final bool enabled;
  final bool hidden;
  final VoidCallback onToggle;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    return GlassTextField(
      controller: controller,
      label: label,
      helperText: isNew
          ? tr(
              context,
              uz: 'Kamida $minPasswordLength ta belgi',
              en: 'At least $minPasswordLength characters',
            )
          : null,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: IconButton(
        tooltip: hidden
            ? tr(context, uz: 'Parolni ko‘rsatish', en: 'Show password')
            : tr(context, uz: 'Parolni yashirish', en: 'Hide password'),
        onPressed: onToggle,
        icon: Icon(
          hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
      obscureText: hidden,
      autocorrect: false,
      enableSuggestions: false,
      enabled: enabled,
      textInputAction: TextInputAction.done,
      autofillHints: [
        isNew ? AutofillHints.newPassword : AutofillHints.password,
      ],
      onSubmitted: onSubmitted,
      validator: (value) {
        final text = value ?? '';
        if (text.isEmpty) {
          return tr(context, uz: 'Parolni yozing.', en: 'Enter a password.');
        }
        if (isNew && text.length < minPasswordLength) {
          return tr(
            context,
            uz: 'Parol juda qisqa.',
            en: 'The password is too short.',
          );
        }
        return null;
      },
    );
  }
}

class AuthNotice extends StatelessWidget {
  const AuthNotice({super.key, required this.text, required this.isError});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? TogetherColors.error : TogetherColors.success;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.mark_email_read_outlined,
              color: color,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}
