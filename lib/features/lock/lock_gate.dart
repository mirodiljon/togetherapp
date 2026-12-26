import 'package:flutter/material.dart';

import '../../core/app_lock.dart';
import '../../core/localization.dart';
import 'pin_pad.dart';

/// Wraps the whole app. While the lock is on and shut, it shows the PIN screen
/// instead of the app, and it shuts again whenever the app leaves the screen.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.lock, required this.child});

  final AppLock lock;
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeBiometric());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Shut it the moment the app goes away, so the next glance asks again.
    if (state == AppLifecycleState.paused) {
      widget.lock.lock();
    } else if (state == AppLifecycleState.resumed) {
      _maybeBiometric();
    }
  }

  Future<void> _maybeBiometric() async {
    if (_asking || !widget.lock.isLocked || !widget.lock.useBiometric) return;
    _asking = true;
    try {
      await widget.lock.unlockWithBiometric(
        tr(context, uz: 'Together’ni oching', en: 'Open Together'),
      );
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.lock,
      builder: (context, child) {
        if (!widget.lock.isLocked) return widget.child;
        return _UnlockScreen(lock: widget.lock, onBiometric: _maybeBiometric);
      },
    );
  }
}

class _UnlockScreen extends StatefulWidget {
  const _UnlockScreen({required this.lock, required this.onBiometric});

  final AppLock lock;
  final Future<void> Function() onBiometric;

  @override
  State<_UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<_UnlockScreen> {
  String? _error;

  void _submit(String pin) {
    if (widget.lock.verify(pin)) {
      widget.lock.unlock();
    } else {
      setState(() {
        _error = tr(context, uz: 'Noto‘g‘ri PIN', en: 'Wrong PIN');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: PinPad(
              title: tr(
                context,
                uz: 'Together qulflangan',
                en: 'Together is locked',
              ),
              subtitle: tr(
                context,
                uz: 'Ochish uchun PIN kodni kiriting.',
                en: 'Enter your PIN to open it.',
              ),
              error: _error,
              onComplete: _submit,
              onBiometric: widget.lock.useBiometric ? widget.onBiometric : null,
            ),
          ),
        ),
      ),
    );
  }
}
