import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../widgets/gold_pill_button.dart';

/// Welcome page shown after the splash while signed out: the Garuda food artwork
/// (`welcome_hero.jpg`, the design minus its baked-in status bar, dots and button) over the
/// city skyline, with "Get Started" opening the phone login.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  /// Width:height of `welcome_skyline.jpg`, so the skyline keeps its shape at any width.
  static const double _skylineAspect = 738 / 120;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.wine,
        body: Center(
          // Phone-shaped column on web and tablets, so the artwork isn't stretched.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Stack(
              children: [
                const Align(
                  alignment: Alignment.bottomCenter,
                  child: AspectRatio(
                    aspectRatio: _skylineAspect,
                    child: Image(
                      image: AssetImage('assets/images/welcome_skyline.jpg'),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                Column(
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
                            'assets/images/welcome_hero.jpg',
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                          ),
                          // Fades the artwork's lower edge into the page behind the button.
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, AppColors.wine],
                                stops: [0.9, 1.0],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        48,
                        20,
                        48,
                        bottomInset + 56,
                      ),
                      child: GoldPillButton(
                        label: 'Get Started',
                        showChevron: true,
                        onPressed: () => context.push(RoutePaths.phoneEntry),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
