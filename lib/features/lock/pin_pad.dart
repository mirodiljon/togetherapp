import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/localization.dart';

/// A PIN entry: a row of dots and a number pad. It gathers digits and hands
/// the finished PIN back. The parent decides what the PIN means.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.title,
    required this.onComplete,
    this.subtitle,
    this.length = 4,
    this.error,
    this.onBiometric,
  });

  final String title;
  final String? subtitle;
  final int length;

  /// Shown under the dots, in red, after a wrong try.
  final String? error;

  final ValueChanged<String> onComplete;

  /// When set, a fingerprint button shows beside the keypad.
  final Future<void> Function()? onBiometric;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';

  void _tap(String digit) {
    if (_pin.length >= widget.length) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += digit);
    if (_pin.length == widget.length) {
      final pin = _pin;
      // Clear for the next try; the parent shows any error.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _pin = '');
      });
      widget.onComplete(pin);
    }
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(widget.title, style: theme.textTheme.headlineSmall),
        if (widget.subtitle != null) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              widget.subtitle!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
        const SizedBox(height: 28),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.length; i++)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 8),
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < _pin.length
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.5),
                    width: 2,
                  ),
                ),
              ),
          ],
        ),
        SizedBox(
          height: 24,
          child: widget.error == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    widget.error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 16),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [for (final d in row) _Key(d, () => _tap(d))],
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 76,
              height: 76,
              child: widget.onBiometric == null
                  ? null
                  : IconButton(
                      onPressed: () => widget.onBiometric!(),
                      tooltip: tr(
                        context,
                        uz: 'Barmoq izi yoki yuz',
                        en: 'Fingerprint or face',
                      ),
                      icon: const Icon(Icons.fingerprint_rounded, size: 30),
                    ),
            ),
            _Key('0', () => _tap('0')),
            SizedBox(
              width: 76,
              height: 76,
              child: IconButton(
                onPressed: _backspace,
                tooltip: tr(context, uz: 'O‘chirish', en: 'Delete'),
                icon: const Icon(Icons.backspace_outlined),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key(this.digit, this.onTap);

  final String digit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(6),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Ink(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.6,
            ),
          ),
          child: Center(
            child: Text(digit, style: theme.textTheme.headlineSmall),
          ),
        ),
      ),
    );
  }
}
