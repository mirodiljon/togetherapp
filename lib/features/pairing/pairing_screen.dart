import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/glass_text_field.dart';
import 'pairing_api.dart';

/// Connects two people: one makes a code, the other enters it, and the first
/// one then agrees by hand. Pops with `true` once they are a pair.
class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key, required this.api});

  final PairingApi api;

  /// How long the server accepts a code.
  static const codeLifetime = Duration(minutes: 10);
  static const pollInterval = Duration(seconds: 4);

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen>
    with WidgetsBindingObserver {
  final _codeInput = TextEditingController();

  Timer? _poll;
  String? _code;
  DateTime? _codeEndsAt;
  List<PairRequest> _incoming = const [];
  SentRequestState _sent = SentRequestState.none;

  /// Whether a request was sent from this screen: an old rejection is no news.
  bool _sentHere = false;
  bool _creating = false;
  bool _sending = false;
  bool _checking = false;
  bool _done = false;
  String? _answering;
  String? _codeError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _codeInput.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
      _poll = null;
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(PairingScreen.pollInterval, (_) => _check());
    _check();
  }

  /// Requests are not sent over realtime, so this asks every few seconds, and
  /// only while the screen is open.
  Future<void> _check() async {
    if (_checking || _done) return;
    _checking = true;
    try {
      final (paired, incoming, sent) = await (
        widget.api.isPaired(),
        widget.api.incoming(),
        widget.api.sent(),
      ).wait;
      if (!mounted || _done) return;
      if (paired) return _finish();
      setState(() {
        _incoming = incoming;
        _sent = sent;
        final endsAt = _codeEndsAt;
        if (endsAt != null && !DateTime.now().isBefore(endsAt)) {
          _code = null;
          _codeEndsAt = null;
        }
      });
    } catch (error) {
      // A missed check is not worth a message; the next one follows shortly.
      debugPrint('Pairing check: $error');
    } finally {
      _checking = false;
    }
  }

  void _finish() {
    if (_done) return;
    _done = true;
    _poll?.cancel();
    _say(tr(context, uz: 'Endi ikkovingiz birgasiz!', en: 'You’re connected!'));
    Navigator.of(context).pop(true);
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _create() async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final code = await widget.api.createCode();
      if (!mounted) return;
      setState(() {
        _code = code;
        _codeEndsAt = DateTime.now().add(PairingScreen.codeLifetime);
        // The server turns older requests down when a new code is made.
        _incoming = const [];
      });
    } catch (error) {
      if (mounted) _say(friendlyError(context, error));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _copy() async {
    final code = _code;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      _say(tr(context, uz: 'Kod nusxalandi.', en: 'Code copied.'));
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    final code = _codeInput.text.trim().toUpperCase();
    if (code.length != 6) {
      setState(
        () => _codeError = tr(
          context,
          uz: 'Kod 6 ta belgidan iborat.',
          en: 'The code has 6 characters.',
        ),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _codeError = null;
    });
    try {
      await widget.api.sendRequest(code);
      if (!mounted) return;
      setState(() {
        _sent = SentRequestState.waiting;
        _sentHere = true;
        _codeInput.clear();
      });
    } catch (error) {
      if (mounted) setState(() => _codeError = friendlyError(context, error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _answer(PairRequest request, {required bool accept}) async {
    if (_answering != null) return;
    setState(() => _answering = request.id);
    try {
      if (accept) {
        await widget.api.approve(request.id);
        if (mounted) _finish();
        return;
      }
      await widget.api.reject(request.id);
      if (!mounted) return;
      setState(
        () => _incoming = [
          for (final item in _incoming)
            if (item.id != request.id) item,
        ],
      );
    } catch (error) {
      if (!mounted) return;
      final expired = '$error'.contains('invalid or expired');
      _say(
        accept && expired
            ? tr(
                context,
                uz:
                    'Kodning 10 daqiqasi tugagan. Yangi kod yarating, juftingiz '
                    'uni qayta kiritsin.',
                en:
                    'The code’s 10 minutes are over. Create a new one for your '
                    'partner to enter.',
              )
            : friendlyError(context, error),
      );
    } finally {
      if (mounted) setState(() => _answering = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, uz: 'Juftlikni ulash', en: 'Connect')),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                for (final request in _incoming) ...[
                  _incomingCard(request),
                  const SizedBox(height: 14),
                ],
                if (_sent == SentRequestState.waiting) ...[
                  _waitingCard(),
                  const SizedBox(height: 14),
                ] else if (_sentHere && _sent == SentRequestState.rejected) ...[
                  _rejectedCard(),
                  const SizedBox(height: 14),
                ],
                _createCard(),
                const SizedBox(height: 14),
                if (_sent != SentRequestState.waiting) _enterCard(),
                const SizedBox(height: 18),
                Text(
                  tr(
                    context,
                    uz:
                        'Juftlikda faqat ikki kishi bo‘ladi, ulanish uchun '
                        'ikkovingiz ham rozi bo‘lishingiz kerak.',
                    en:
                        'A pair is exactly two people, and both of you have to '
                        'agree.',
                  ),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _heading(IconData icon, String title, String text) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: TogetherColors.primary.withValues(alpha: 0.14),
          child: Icon(icon, color: TogetherColors.primary, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(text, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }

  Widget _incomingCard(PairRequest request) {
    final name =
        request.name ??
        tr(context, uz: 'Ismini yozmagan odam', en: 'Someone without a name');
    final busy = _answering == request.id;
    return GlassCard(
      borderColorLight: TogetherColors.primary,
      borderColorDark: TogetherColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(
            Icons.favorite_rounded,
            tr(context, uz: '$name ulanmoqchi', en: '$name wants to connect'),
            tr(
              context,
              uz:
                  'Faqat uni tanisangiz qabul qiling: suhbat, rasmlar va '
                  'kundalik umumiy bo‘ladi.',
              en:
                  'Accept only if you know them: you will share a chat, photos '
                  'and a diary.',
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  variant: GlassButtonVariant.secondary,
                  isDisabled: _answering != null,
                  onPressed: () => _answer(request, accept: false),
                  child: Text(tr(context, uz: 'Rad etish', en: 'Decline')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  isLoading: busy,
                  isDisabled: _answering != null && !busy,
                  onPressed: () => _answer(request, accept: true),
                  child: Text(tr(context, uz: 'Qabul qilish', en: 'Accept')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _waitingCard() {
    return GlassCard(
      child: _heading(
        Icons.hourglass_top_rounded,
        tr(context, uz: 'So‘rovingiz yuborilgan', en: 'Your request is sent'),
        tr(
          context,
          uz:
              'Juftingiz shu sahifani ochib, qabul qilishi kerak. Kodning '
              'muddati tugagan bo‘lsa, u yangi kod yaratsin yoki siz unga '
              'pastdan kod bering.',
          en:
              'Your partner has to open this page and accept. If the code ran '
              'out, they can make a new one, or you can give them yours from '
              'below.',
        ),
      ),
    );
  }

  Widget _rejectedCard() {
    return GlassCard(
      child: _heading(
        Icons.info_outline_rounded,
        tr(context, uz: 'So‘rov qabul qilinmadi', en: 'Request not accepted'),
        tr(
          context,
          uz: 'Juftingiz bilan gaplashib, yangi kod so‘rang.',
          en: 'Talk to your partner and ask for a new code.',
        ),
      ),
    );
  }

  Widget _createCard() {
    final code = _code;
    final minutesLeft = _codeEndsAt == null
        ? 0
        : (_codeEndsAt!.difference(DateTime.now()).inSeconds / 60).ceil();
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(
            Icons.key_rounded,
            tr(context, uz: 'Kod yaratish', en: 'Create a code'),
            tr(
              context,
              uz:
                  'Kodni juftingizga yuboring. U kiritgach, siz shu yerda '
                  'qabul qilasiz.',
              en:
                  'Send it to your partner. Once they enter it, you accept '
                  'here.',
            ),
          ),
          const SizedBox(height: 14),
          if (code != null) ...[
            Semantics(
              label: code.split('').join(' '),
              excludeSemantics: true,
              child: InkWell(
                onTap: _copy,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: TogetherColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      code,
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 8,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                context,
                uz: 'Yana $minutesLeft daqiqa ishlaydi. Shu sahifani yopmang.',
                en: 'Works for $minutesLeft more min. Keep this page open.',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: GlassButton(
                    variant: GlassButtonVariant.secondary,
                    isLoading: _creating,
                    onPressed: _create,
                    child: Text(tr(context, uz: 'Yangi kod', en: 'New code')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GlassButton(
                    onPressed: _copy,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    child: Text(tr(context, uz: 'Nusxalash', en: 'Copy')),
                  ),
                ),
              ],
            ),
          ] else
            GlassButton(
              expanded: true,
              isLoading: _creating,
              onPressed: _create,
              child: Text(tr(context, uz: 'Kod yaratish', en: 'Create code')),
            ),
        ],
      ),
    );
  }

  Widget _enterCard() {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(
            Icons.login_rounded,
            tr(context, uz: 'Kodni kiritish', en: 'Enter a code'),
            tr(
              context,
              uz: 'Juftingiz yuborgan 6 ta belgini yozing.',
              en: 'Type the 6 characters your partner sent you.',
            ),
          ),
          const SizedBox(height: 14),
          GlassTextField(
            key: const ValueKey('pair-code-input'),
            controller: _codeInput,
            hint: 'K7M2QX',
            errorText: _codeError,
            enabled: !_sending,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            inputFormatters: [PairCodeFormatter()],
            onChanged: (_) {
              if (_codeError != null) setState(() => _codeError = null);
            },
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 12),
          GlassButton(
            expanded: true,
            isLoading: _sending,
            onPressed: _send,
            child: Text(tr(context, uz: 'So‘rov yuborish', en: 'Send request')),
          ),
        ],
      ),
    );
  }
}

/// Keeps six capital letters and digits, also when the code was pasted with
/// spaces or with words around it.
class PairCodeFormatter extends TextInputFormatter {
  static final _other = RegExp('[^A-Z0-9]');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var text = newValue.text.toUpperCase().replaceAll(_other, '');
    if (text.length > 6) text = text.substring(0, 6);
    if (text == newValue.text) return newValue;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
