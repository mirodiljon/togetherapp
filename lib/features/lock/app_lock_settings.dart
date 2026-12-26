import 'package:flutter/material.dart';

import '../../core/app_lock.dart';
import '../../core/localization.dart';
import 'pin_pad.dart';

/// Turning the app lock on and off, and whether the fingerprint or face may
/// stand in for the PIN.
class AppLockSettingsScreen extends StatefulWidget {
  const AppLockSettingsScreen({super.key, required this.lock});

  final AppLock lock;

  @override
  State<AppLockSettingsScreen> createState() => _AppLockSettingsScreenState();
}

class _AppLockSettingsScreenState extends State<AppLockSettingsScreen> {
  bool _hasBiometric = false;

  @override
  void initState() {
    super.initState();
    widget.lock.hasBiometric().then((value) {
      if (mounted) setState(() => _hasBiometric = value);
    });
  }

  Future<void> _enable() async {
    final pin = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => _SetPinScreen(lock: widget.lock)),
    );
    if (pin == null || !mounted) return;
    await widget.lock.setPin(pin, useBiometric: _hasBiometric);
    if (mounted) setState(() {});
  }

  Future<void> _turnOff() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _ConfirmPinScreen(
          lock: widget.lock,
          title: tr(context, uz: 'PIN kodni kiriting', en: 'Enter your PIN'),
        ),
      ),
    );
    if (ok == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final lock = widget.lock;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, uz: 'Ilova qulfi', en: 'App lock')),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: lock,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                tr(
                  context,
                  uz:
                      'Qulf yoqilsa, Together’ni ochish uchun PIN so‘raladi. '
                      'Shunda telefoningizni olgan odam yozishmalaringizni '
                      'ko‘ra olmaydi.',
                  en:
                      'With the lock on, Together asks for a PIN to open. Then '
                      'someone who picks up your phone can’t read your chat.',
                ),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              if (!lock.isOn)
                FilledButton.icon(
                  onPressed: _enable,
                  icon: const Icon(Icons.lock_outline_rounded),
                  label: Text(
                    tr(context, uz: 'Qulfni yoqish', en: 'Turn on the lock'),
                  ),
                )
              else ...[
                if (_hasBiometric)
                  SwitchListTile(
                    value: lock.useBiometric,
                    onChanged: lock.setUseBiometric,
                    title: Text(
                      tr(
                        context,
                        uz: 'Barmoq izi yoki yuz',
                        en: 'Fingerprint or face',
                      ),
                    ),
                    subtitle: Text(
                      tr(
                        context,
                        uz: 'PIN o‘rniga telefonning o‘z tekshiruvi bilan oching.',
                        en: 'Open with the phone’s own check instead of the PIN.',
                      ),
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _enable,
                  icon: const Icon(Icons.pin_outlined),
                  label: Text(
                    tr(context, uz: 'PIN kodni o‘zgartirish', en: 'Change PIN'),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: _turnOff,
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  icon: const Icon(Icons.lock_open_rounded),
                  label: Text(
                    tr(
                      context,
                      uz: 'Qulfni o‘chirish',
                      en: 'Turn off the lock',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Picks a new PIN and asks for it again, then hands it back.
class _SetPinScreen extends StatefulWidget {
  const _SetPinScreen({required this.lock});

  final AppLock lock;

  @override
  State<_SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends State<_SetPinScreen> {
  String? _first;
  String? _error;

  void _onComplete(String pin) {
    if (_first == null) {
      setState(() {
        _first = pin;
        _error = null;
      });
      return;
    }
    if (_first == pin) {
      Navigator.of(context).pop(pin);
    } else {
      setState(() {
        _first = null;
        _error = tr(
          context,
          uz: 'Mos kelmadi, qaytadan',
          en: 'Did not match, try again',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: PinPad(
              title: _first == null
                  ? tr(context, uz: 'Yangi PIN', en: 'New PIN')
                  : tr(
                      context,
                      uz: 'PIN kodni takrorlang',
                      en: 'Repeat the PIN',
                    ),
              subtitle: tr(context, uz: '4 ta raqam.', en: '4 digits.'),
              error: _error,
              onComplete: _onComplete,
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for the current PIN and turns the lock off when it is right.
class _ConfirmPinScreen extends StatefulWidget {
  const _ConfirmPinScreen({required this.lock, required this.title});

  final AppLock lock;
  final String title;

  @override
  State<_ConfirmPinScreen> createState() => _ConfirmPinScreenState();
}

class _ConfirmPinScreenState extends State<_ConfirmPinScreen> {
  String? _error;

  Future<void> _onComplete(String pin) async {
    final ok = await widget.lock.turnOff(pin);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _error = tr(context, uz: 'Noto‘g‘ri PIN', en: 'Wrong PIN');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: PinPad(
              title: widget.title,
              error: _error,
              onComplete: _onComplete,
            ),
          ),
        ),
      ),
    );
  }
}
