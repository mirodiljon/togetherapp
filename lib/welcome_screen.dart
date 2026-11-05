import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    required this.onCreateAccount,
    required this.onLogIn,
    super.key,
  });

  final VoidCallback onCreateAccount;
  final VoidCallback onLogIn;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 390),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: TogetherColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: TogetherColors.primary,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Together',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: TogetherColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Har yerda, doimo birga.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.68,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const SizedBox(
                    width: 300,
                    height: 240,
                    child: CustomPaint(painter: _CouplePainter()),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Faqat ikkingiz uchun yaratilgan makon.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.68,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: widget.onCreateAccount,
                    child: const Text('Hisob yaratish'),
                  ),
                  const SizedBox(height: 9),
                  OutlinedButton(
                    onPressed: widget.onLogIn,
                    child: const Text('Kirish'),
                  ),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CouplePainter extends CustomPainter {
  const _CouplePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 300;
    canvas.save();
    canvas.scale(scale, scale);

    final glowPaint = Paint()..color = const Color(0xFFEDE7FF);
    canvas.drawOval(const Rect.fromLTWH(25, 173, 250, 45), glowPaint);

    final backBody = Paint()..color = const Color(0xFF9B81DE);
    final frontBody = Paint()..color = const Color(0xFFB395ED);
    final hair = Paint()..color = const Color(0xFF352A3E);
    final skin = Paint()..color = const Color(0xFFFFD6C1);
    final faceShade = Paint()..color = const Color(0xFFF3BCA9);
    final eye = Paint()..color = const Color(0xFF322A3A);
    final blush = Paint()
      ..color = const Color(0xFFEFA9B8).withValues(alpha: 0.58);

    final leftBody = Path()
      ..moveTo(48, 204)
      ..lineTo(58, 143)
      ..quadraticBezierTo(65, 123, 92, 123)
      ..lineTo(126, 128)
      ..quadraticBezierTo(144, 139, 151, 204)
      ..close();
    canvas.drawPath(leftBody, backBody);

    final rightBody = Path()
      ..moveTo(123, 207)
      ..lineTo(133, 149)
      ..quadraticBezierTo(141, 130, 166, 130)
      ..lineTo(202, 136)
      ..quadraticBezierTo(221, 148, 228, 207)
      ..close();
    canvas.drawPath(rightBody, frontBody);

    canvas.drawCircle(const Offset(100, 91), 39, hair);
    canvas.drawCircle(const Offset(100, 98), 32, skin);
    canvas.drawCircle(
      const Offset(111, 106),
      20,
      faceShade..color = const Color(0xFFFFD6C1),
    );

    final leftHair = Path()
      ..moveTo(66, 94)
      ..quadraticBezierTo(61, 58, 91, 48)
      ..quadraticBezierTo(119, 43, 137, 72)
      ..lineTo(128, 86)
      ..quadraticBezierTo(113, 72, 98, 79)
      ..quadraticBezierTo(82, 88, 66, 94)
      ..close();
    canvas.drawPath(leftHair, hair);

    canvas.drawCircle(const Offset(174, 102), 34, hair);
    canvas.drawCircle(const Offset(174, 107), 29, skin);
    canvas.drawCircle(
      const Offset(185, 112),
      17,
      faceShade..color = const Color(0xFFFFD6C1),
    );
    final rightHair = Path()
      ..moveTo(147, 101)
      ..quadraticBezierTo(148, 68, 173, 66)
      ..quadraticBezierTo(199, 65, 208, 92)
      ..quadraticBezierTo(194, 80, 183, 85)
      ..quadraticBezierTo(169, 91, 147, 101)
      ..close();
    canvas.drawPath(rightHair, hair);

    canvas.drawCircle(const Offset(88, 100), 2.4, eye);
    canvas.drawCircle(const Offset(107, 100), 2.4, eye);
    canvas.drawCircle(const Offset(163, 109), 2.2, eye);
    canvas.drawCircle(const Offset(180, 109), 2.2, eye);
    canvas.drawCircle(const Offset(82, 111), 4, blush);
    canvas.drawCircle(const Offset(113, 111), 4, blush);
    canvas.drawCircle(const Offset(157, 119), 3.5, blush);
    canvas.drawCircle(const Offset(185, 119), 3.5, blush);

    final smilePaint = Paint()
      ..color = const Color(0xFFAD6476)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final smile = Path()
      ..moveTo(91, 117)
      ..quadraticBezierTo(98, 124, 105, 117);
    canvas.drawPath(smile, smilePaint);
    final secondSmile = Path()
      ..moveTo(165, 126)
      ..quadraticBezierTo(172, 132, 179, 126);
    canvas.drawPath(secondSmile, smilePaint);

    final heartPath = Path()
      ..moveTo(245, 60)
      ..cubicTo(245, 48, 261, 46, 266, 59)
      ..cubicTo(273, 47, 289, 53, 286, 66)
      ..cubicTo(283, 77, 266, 87, 266, 87)
      ..cubicTo(266, 87, 246, 75, 245, 60)
      ..close();
    final heartPaint = Paint()..color = const Color(0xFFB68BE8);
    canvas.drawPath(heartPath, heartPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CouplePainter oldDelegate) => false;
}
