import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Splash logo: the Garuda eagle turns in with a 3D perspective flip, catches a gold
/// light sweep, then hovers (a slow tilt, a glow and a ground shadow) while the app
/// restores the session. The motion itself says "loading", so the splash needs no spinner.
/// Honours the system's reduce-motion setting with a still logo.
class EagleIntro extends StatefulWidget {
  final double width;

  const EagleIntro({super.key, this.width = 260});

  @override
  State<EagleIntro> createState() => _EagleIntroState();
}

class _EagleIntroState extends State<EagleIntro> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  late final AnimationController _hover = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3000),
  );

  @override
  void initState() {
    super.initState();
    _intro.forward().whenComplete(() {
      if (mounted) _hover.repeat();
    });
  }

  @override
  void dispose() {
    _intro.dispose();
    _hover.dispose();
    super.dispose();
  }

  static double _phase(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final logo = Image.asset(
      'assets/images/logo.png',
      width: widget.width,
      fit: BoxFit.contain,
    );
    if (MediaQuery.of(context).disableAnimations) return logo;

    return AnimatedBuilder(
      animation: Listenable.merge([_intro, _hover]),
      child: logo,
      builder: (context, child) {
        final t = _intro.value;
        final turn = Curves.easeOutBack.transform(_phase(t, 0, 0.75));
        final fade = Curves.easeOut.transform(_phase(t, 0, 0.4));
        final h = _hover.value * 2 * math.pi;

        // Intro: from turned-away and small to facing front. Hover: a slow 3D sway.
        final rotY = (1 - turn) * -1.2 + math.sin(h) * 0.09;
        final rotX = (1 - turn) * 0.4 + math.sin(2 * h) * 0.03;
        final lift = math.sin(h) * 6;
        final scale = 0.55 + 0.45 * turn;

        // A light sweep during the intro, then one at the start of every hover cycle.
        final sweep = _intro.isCompleted
            ? _phase(_hover.value, 0, 0.35)
            : _phase(t, 0.55, 1);

        final transform = Matrix4.identity()
          ..setEntry(3, 2, 0.0012) // perspective, so the turn reads as 3D
          ..translateByDouble(0, -lift, 0, 1)
          ..rotateX(rotX)
          ..rotateY(rotY)
          ..scaleByDouble(scale, scale, scale, 1);

        return Opacity(
          opacity: fade,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  // Warm glow behind the eagle, breathing with the hover.
                  Container(
                    width: widget.width * 0.55,
                    height: widget.width * 0.35,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.secondary.withValues(
                            alpha: 0.22 + 0.1 * math.sin(h),
                          ),
                          blurRadius: 90,
                          spreadRadius: 18,
                        ),
                      ],
                    ),
                  ),
                  Transform(
                    alignment: Alignment.center,
                    transform: transform,
                    child: _LightSweep(progress: sweep, child: child!),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Ground shadow: tighter and darker as the eagle dips, wider as it rises.
              Container(
                width:
                    widget.width * (0.42 + lift / 200) * turn.clamp(0.0, 1.0),
                height: 12,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.width),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55 - lift / 40),
                      blurRadius: 14,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A soft white band crossing the logo's opaque pixels only (srcATop), like light
/// catching gold. [progress] 0 → 1 moves it left to right; outside that it's off.
class _LightSweep extends StatelessWidget {
  final double progress;
  final Widget child;

  const _LightSweep({required this.progress, required this.child});

  @override
  Widget build(BuildContext context) {
    if (progress <= 0 || progress >= 1) return child;
    final c = progress;
    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (rect) => LinearGradient(
        begin: const Alignment(-1, -0.4),
        end: const Alignment(1, 0.4),
        colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: 0.45),
          Colors.white.withValues(alpha: 0),
        ],
        stops: [(c - 0.12).clamp(0.0, 1.0), c, (c + 0.12).clamp(0.0, 1.0)],
      ).createShader(rect),
      child: child,
    );
  }
}
