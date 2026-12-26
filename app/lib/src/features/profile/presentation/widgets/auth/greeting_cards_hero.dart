import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Above the sign-in tabs: three tilted flashcards that say hello, each in a language of its
/// own, and turn over to another greeting one after the other. They rise into place when the
/// screen opens, stand still when the device asks for less motion, and make room for the
/// keyboard while it is up.
class GreetingCardsHero extends StatefulWidget {
  const GreetingCardsHero({super.key});

  /// Language code (its flag) and "hello" in that language.
  static const greetings = <(String, String)>[
    ('it', 'Ciao'),
    ('jp', 'こんにちは'),
    ('es', 'Hola'),
    ('fr', 'Bonjour'),
    ('en', 'Hello'),
    ('de', 'Hallo'),
    ('no', 'Hei'),
    ('th', 'สวัสดี'),
    ('lt', 'Labas'),
    ('pt', 'Olá'),
    ('ko', '안녕'),
    ('el', 'Γεια'),
    ('nl', 'Hoi'),
    ('sv', 'Hej'),
    ('tr', 'Merhaba'),
    ('pl', 'Cześć'),
  ];

  @override
  State<GreetingCardsHero> createState() => _GreetingCardsHeroState();
}

class _GreetingCardsHeroState extends State<GreetingCardsHero> {
  static const _angles = [-0.12, 0.03, 0.11];
  static const _turnEvery = Duration(milliseconds: 1900);

  /// The greeting each card shows, as an index into [GreetingCardsHero.greetings].
  final _shown = [0, 1, 2];
  int _next = 3;
  int _turns = 0;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(_turnEvery, (_) => _turnOne());
    }
  }

  void _turnOne() {
    if (!mounted) return;
    setState(() {
      _shown[_turns % _shown.length] = _next;
      _next = (_next + 1) % GreetingCardsHero.greetings.length;
      _turns++;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: keyboardUp
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _shown.length; i++)
                    Padding(
                      padding: EdgeInsets.only(
                        left: i == 0 ? 0 : 10,
                        // The middle card stands a little higher.
                        top: i == 1 ? 0 : 10,
                        bottom: i == 1 ? 10 : 0,
                      ),
                      child: _Rising(
                        delay: Duration(milliseconds: 90 * i),
                        child: _GreetingCard(
                          greeting: GreetingCardsHero.greetings[_shown[i]],
                          angle: _angles[i],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// Fades and slides its child up once, after [delay].
class _Rising extends StatefulWidget {
  const _Rising({required this.delay, required this.child});

  final Duration delay;
  final Widget child;

  @override
  State<_Rising> createState() => _RisingState();
}

class _RisingState extends State<_Rising> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutBack);
  Timer? _start;

  @override
  void initState() {
    super.initState();
    _start = Timer(widget.delay, _controller.forward);
  }

  @override
  void dispose() {
    _start?.cancel();
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _controller.value.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, (1 - _curve.value) * 28), child: child),
      ),
    );
  }
}

class _GreetingCard extends StatelessWidget {
  const _GreetingCard({required this.greeting, required this.angle});

  final (String, String) greeting;
  final double angle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final (code, word) = greeting;
    return Transform.rotate(
      angle: angle,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) => AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0015)
              ..rotateY((1 - animation.value) * math.pi / 2),
            child: Opacity(opacity: animation.value.clamp(0.0, 1.0), child: child),
          ),
        ),
        child: Container(
          key: ValueKey(code),
          width: 84,
          height: 104,
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outline.withValues(alpha: isLight ? 0.15 : 0.3)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isLight ? 0.08 : 0.35),
                blurRadius: 16,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              LanguageFlagWidget(languageCode: code, size: 36),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  word,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: AppTypography.wordFontFamily,
                    fontSize: 17,
                    height: 1.15,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
