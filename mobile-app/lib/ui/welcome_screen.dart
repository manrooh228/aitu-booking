import '../l10n/app_localizations.dart';

import 'package:material_ui/material_ui.dart';

import '../auth/auth_repository.dart';
import 'auth_screen.dart';
import 'components.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.repository});
  final AuthRepository repository;
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else if (!started) {
      _intro.forward();
    }
    started = true;
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  Widget reveal(Widget child, double begin, double end) => FadeTransition(
    // Opacity does not disable hit testing: actions work from the first frame.
    alwaysIncludeSemantics: true,
    opacity: _intro.drive(
      CurveTween(curve: Interval(begin, end, curve: Curves.easeOut)),
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void open(bool register) => Navigator.of(context).push(
      bookingRoute(
        context,
        AuthScreen(repository: widget.repository, register: register),
      ),
    );
    return ScreenBody(
      children: [
        reveal(
          AspectRatio(
            aspectRatio: 357 / 324,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = constraints.maxWidth / 357;
                return ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: ColoredBox(
                    color: const Color(0xFFE8E2FF),
                    child: Stack(
                      children: [
                        // Figma export of the original clipped/rotated campus instance.
                        // Dark export is unavailable due to Figma's Starter request limit.
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 55 * scale,
                          child: Image.asset(
                            'assets/images/campus_light.png',
                            fit: BoxFit.fitWidth,
                            excludeFromSemantics: true,
                          ),
                        ),
                        Positioned(
                          left: 145 * scale,
                          top: 129 * scale,
                          child: ScaleTransition(
                            scale: _intro.drive(
                              Tween(begin: 0.92, end: 1.0).chain(
                                CurveTween(
                                  curve: const Interval(
                                    0,
                                    0.7,
                                    curve: Curves.easeOutCubic,
                                  ),
                                ),
                              ),
                            ),
                            child: Container(
                              width: 85 * scale,
                              height: 31 * scale,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFD48A),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                'C1.2.237L',
                                style: TextStyle(
                                  fontSize: 12 * scale,
                                  color: const Color(0xFF49371A),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 183 * scale,
                          top: 163 * scale,
                          child: Container(
                            width: 10 * scale,
                            height: 10 * scale,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFC267),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          0,
          0.7,
        ),
        const SizedBox(height: 38),
        reveal(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('Добро пожаловать в'),
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 18),
              ),
              Text('AITU Booking', style: theme.textTheme.headlineLarge),
              const SizedBox(height: 14),
              Text(
                context.tr(
                  'Найди свободную аудиторию или запишись\nна консультацию к преподавателю.',
                ),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          0.15,
          0.85,
        ),
        const SizedBox(height: 40),
        const Spacer(),
        reveal(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ActionButton(
                text: context.tr('Войти'),
                onPressed: () => open(false),
              ),
              const SizedBox(height: 12),
              ActionButton(
                text: context.tr('Создать аккаунт'),
                secondary: true,
                onPressed: () => open(true),
              ),
            ],
          ),
          0.25,
          1,
        ),
      ],
    );
  }
}
