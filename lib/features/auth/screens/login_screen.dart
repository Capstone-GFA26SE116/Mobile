import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../../core/widgets/metanoia_logo.dart';
import '../../onboarding/screens/onboarding_screen.dart';
import '../data/auth_repository.dart';
import 'auth_gate.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _repository = AuthRepository();
  bool _signingIn = false;

  Future<void> _signIn() async {
    if (_signingIn) return;
    setState(() => _signingIn = true);
    try {
      final user = await _repository.signInWithGoogle();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => user.isNewUser && user.role != 'Admin'
              ? const OnboardingScreen()
              : const AuthGate(),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
      setState(() => _signingIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final compact =
                      bounds.maxHeight <
                      340 * MediaQuery.textScalerOf(context).scale(1);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const MetanoiaLogo(size: 30),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Metanoia',
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: colors.onSurface,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.8,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!compact)
                        Flexible(
                          child: ExcludeSemantics(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: CustomPaint(
                                size: const Size(284, 186),
                                painter: _PlannerIllustration(colors),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Sign in',
                            style: theme.textTheme.displaySmall?.copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -1.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (!compact)
                            Text(
                              'Your tasks, schedule, and focus sessions in one place.',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          SizedBox(height: compact ? 8 : 16),
                          OutlinedButton.icon(
                            onPressed: _signingIn ? null : _signIn,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                              foregroundColor: colors.onSurface,
                              side: BorderSide(color: colors.outline),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: _signingIn
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const FaIcon(
                                    FontAwesomeIcons.google,
                                    size: 18,
                                  ),
                            label: Text(
                              _signingIn
                                  ? 'Signing in…'
                                  : 'Continue with Google',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlannerIllustration extends CustomPainter {
  const _PlannerIllustration(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = colors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final paper = Paint()..color = colors.surface;
    final tint = Paint()
      ..color = Color.alphaBlend(
        colors.primary.withValues(alpha: .12),
        colors.surface,
      );
    final page = RRect.fromLTRBR(0, 0, 182, 122, const Radius.circular(12));
    canvas.save();
    canvas.translate(42, 43);
    canvas.rotate(-.09);
    canvas.drawRRect(page.shift(const Offset(5, 6)), tint);
    canvas.drawRRect(page, paper);
    canvas.drawRRect(page, ink);
    canvas.drawLine(const Offset(0, 30), const Offset(182, 30), ink);
    for (final x in [26.0, 69.0, 113.0, 156.0]) {
      canvas.drawLine(Offset(x, -7), Offset(x, 8), ink);
    }
    for (var row = 0; row < 2; row++) {
      for (var col = 0; col < 5; col++) {
        final box = Rect.fromLTWH(15.0 + col * 32, 44.0 + row * 35, 23, 23);
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(5)),
          row == 0 && col == 2 ? (Paint()..color = colors.primary) : tint,
        );
      }
    }
    canvas.drawPath(
      Path()
        ..moveTo(84, 55)
        ..lineTo(88, 59)
        ..lineTo(96, 50),
      Paint()
        ..color = colors.onPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.restore();
    const clock = Offset(223, 138);
    canvas.drawCircle(clock, 31, paper);
    canvas.drawCircle(clock, 31, ink);
    canvas.drawCircle(clock, 24, tint);
    canvas.drawPath(
      Path()
        ..moveTo(223, 122)
        ..lineTo(223, 138)
        ..lineTo(234, 143),
      ink,
    );
  }

  @override
  bool shouldRepaint(_PlannerIllustration oldDelegate) =>
      oldDelegate.colors != colors;
}
