import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// The maroon "✕ Deny" pill on New Order's map, gold-edged like the rest of the request.
class DenyPill extends StatelessWidget {
  final VoidCallback? onPressed;

  const DenyPill({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      shape: const StadiumBorder(
        side: BorderSide(color: AppColors.secondary, width: 2),
      ),
      elevation: 4,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.close_rounded, color: AppColors.surface),
              const SizedBox(width: 6),
              Text(
                'Deny',
                style: AppTextStyles.titleMedium.copyWith(
                  color: AppColors.surface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Time left to accept a New Order Request ("0:32"); red in the last 10 seconds.
class AcceptCountdown extends StatelessWidget {
  final int secondsLeft;

  const AcceptCountdown({super.key, required this.secondsLeft});

  @override
  Widget build(BuildContext context) {
    final urgent = secondsLeft <= 10;
    final color = urgent ? AppColors.error : AppColors.primary;
    final time =
        '${secondsLeft ~/ 60}:${(secondsLeft % 60).toString().padLeft(2, '0')}';
    return Semantics(
      label: '$secondsLeft seconds left to accept',
      child: Material(
        color: AppColors.surface,
        shape: StadiumBorder(side: BorderSide(color: color, width: 2)),
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.timer_outlined, color: color),
              const SizedBox(width: 6),
              Text(
                time,
                style: AppTextStyles.titleMedium.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The overlapping "New Order" / "New Orders (2 Orders)" tab on top of the request card.
class NewOrderTab extends StatelessWidget {
  final int count;

  const NewOrderTab({super.key, required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.secondary, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Text.rich(
        TextSpan(
          text: count > 1 ? 'New Orders ' : 'New Order',
          style: AppTextStyles.headlineLarge.copyWith(color: AppColors.surface),
          children: [
            if (count > 1)
              TextSpan(
                text: '($count Orders)',
                style: AppTextStyles.titleLarge.copyWith(
                  color: AppColors.surface,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Accept Order" bar with a gold >> knob the Pilot slides to the end. A swipe, not a tap,
/// so a phone in a pocket can't take an order. Shows a spinner while [busy]; slides back
/// when the request fails ([busy] goes false again).
class SwipeToAccept extends StatefulWidget {
  final String label;
  final bool busy;
  final VoidCallback onAccepted;

  const SwipeToAccept({
    super.key,
    required this.label,
    required this.busy,
    required this.onAccepted,
  });

  @override
  State<SwipeToAccept> createState() => _SwipeToAcceptState();
}

class _SwipeToAcceptState extends State<SwipeToAccept> {
  static const double _height = 68;
  static const double _knob = 58;
  static const double _inset = 5;

  /// Past this share of the track, letting go accepts.
  static const double _threshold = 0.8;

  double _dx = 0;
  bool _dragging = false;

  @override
  void didUpdateWidget(covariant SwipeToAccept old) {
    super.didUpdateWidget(old);
    if (old.busy && !widget.busy) setState(() => _dx = 0);
  }

  void _accept(double max) {
    HapticFeedback.mediumImpact();
    setState(() => _dx = max);
    widget.onAccepted();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final max = constraints.maxWidth - _knob - _inset * 2;
        final dx = widget.busy ? max : _dx.clamp(0.0, max);
        return Semantics(
          button: true,
          label: 'Swipe to ${widget.label}',
          onTap: widget.busy ? null : () => _accept(max),
          child: Container(
            height: _height,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primaryDark, AppColors.primary],
              ),
              borderRadius: BorderRadius.circular(_height / 2),
              border: Border.all(color: AppColors.secondary, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadow,
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: _knob),
                  child: Center(
                    child: Text(
                      widget.label,
                      style: AppTextStyles.headlineLarge.copyWith(
                        color: AppColors.surface,
                      ),
                    ),
                  ),
                ),
                AnimatedPositioned(
                  duration: _dragging
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  left: _inset + dx,
                  child: GestureDetector(
                    onHorizontalDragStart: widget.busy
                        ? null
                        : (_) => setState(() => _dragging = true),
                    onHorizontalDragUpdate: widget.busy
                        ? null
                        : (d) => setState(
                            () => _dx = (_dx + d.delta.dx).clamp(0.0, max),
                          ),
                    onHorizontalDragEnd: widget.busy
                        ? null
                        : (_) {
                            setState(() => _dragging = false);
                            if (_dx >= max * _threshold) {
                              _accept(max);
                            } else {
                              setState(() => _dx = 0);
                            }
                          },
                    child: Container(
                      width: _knob,
                      height: _knob,
                      decoration: BoxDecoration(
                        color: AppColors.primaryDeep,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.secondary,
                          width: 2.5,
                        ),
                      ),
                      child: widget.busy
                          ? const Padding(
                              padding: EdgeInsets.all(16),
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: AppColors.secondary,
                              ),
                            )
                          : const Icon(
                              Icons.keyboard_double_arrow_right_rounded,
                              color: AppColors.secondary,
                              size: 36,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
