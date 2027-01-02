import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/schedule_model.dart';

/// The maroon "GARUDA FOOD DELIVERY | <title>" header with a gold edge (Business Hours and
/// Additional Options, Jan 2027 design).
class BrandedHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;

  const BrandedHeader({super.key, required this.title});

  @override
  Size get preferredSize => const Size.fromHeight(88);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return Container(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primaryDeep, AppColors.primary],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: Border(
          bottom: BorderSide(color: AppColors.secondary, width: 4),
        ),
      ),
      child: SizedBox(
        height: 84,
        child: Row(
          children: [
            if (canPop)
              IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.surface,
                ),
              )
            else
              const SizedBox(width: 16),
            Image.asset(
              'assets/images/logo.png',
              height: 64,
              semanticLabel: 'Garuda',
            ),
            Container(
              width: 2,
              height: 46,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: AppColors.secondary,
            ),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.titleLarge.copyWith(
                  color: AppColors.surface,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }
}

/// The cream rounded card every row on these screens sits on.
BoxDecoration scheduleCardDecoration({Color color = AppColors.surface}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.secondary.withValues(alpha: 0.5)),
      boxShadow: [
        BoxShadow(
          color: AppColors.primary.withValues(alpha: 0.05),
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ],
    );

/// Green "✓ Open" / grey "Closed" pill.
class OpenPill extends StatelessWidget {
  final bool isOpen;
  final String? label;

  const OpenPill({super.key, required this.isOpen, this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: isOpen ? AppColors.success : AppColors.textSecondary,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isOpen ? Icons.check_rounded : Icons.do_not_disturb_on_outlined,
            size: 18,
            color: AppColors.surface,
          ),
          const SizedBox(width: 6),
          Text(
            label ?? (isOpen ? 'Open' : 'Closed'),
            style: AppTextStyles.labelLarge.copyWith(color: AppColors.surface),
          ),
        ],
      ),
    );
  }
}

const _slotIcons = [
  Icons.free_breakfast_rounded,
  Icons.restaurant_rounded,
  Icons.local_drink_rounded,
  Icons.room_service_rounded,
];
const _slotSubtitles = ['(Morning)', '(Afternoon)', '(Snacks)', '(Night)'];

/// One meal slot: icon, name, tappable opening – closing times, Enabled chip and switch.
class SlotCard extends StatelessWidget {
  final HourSlotModel slot;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickOpening;
  final VoidCallback onPickClosing;

  const SlotCard({
    super.key,
    required this.slot,
    required this.onToggle,
    required this.onPickOpening,
    required this.onPickClosing,
  });

  @override
  Widget build(BuildContext context) {
    final on = slot.isEnabled;
    final timeStyle = AppTextStyles.labelLarge.copyWith(
      color: on ? AppColors.primary : AppColors.textDisabled,
      fontWeight: FontWeight.w700,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      decoration: scheduleCardDecoration(),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: on ? AppColors.primary : AppColors.textDisabled,
            child: Icon(
              _slotIcons[slot.slot],
              color: AppColors.surface,
              size: 24,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 84,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  slot.name,
                  style: AppTextStyles.titleMedium.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                Text(_slotSubtitles[slot.slot], style: AppTextStyles.bodySmall),
              ],
            ),
          ),
          Container(width: 1, height: 44, color: AppColors.secondary),
          Expanded(
            child: Column(
              children: [
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _TimeButton(
                      label: Formatters.clock12(slot.openingTime),
                      style: timeStyle,
                      onTap: onPickOpening,
                    ),
                    Text(' – ', style: timeStyle),
                    _TimeButton(
                      label: Formatters.clock12(slot.closingTime),
                      style: timeStyle,
                      onTap: onPickClosing,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _EnabledChip(enabled: on),
              ],
            ),
          ),
          Switch(
            value: on,
            activeThumbColor: AppColors.surface,
            activeTrackColor: AppColors.primary,
            onChanged: onToggle,
          ),
        ],
      ),
    );
  }
}

class _TimeButton extends StatelessWidget {
  final String label;
  final TextStyle style;
  final VoidCallback onTap;

  const _TimeButton({
    required this.label,
    required this.style,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Text(label, style: style),
      ),
    );
  }
}

class _EnabledChip extends StatelessWidget {
  final bool enabled;

  const _EnabledChip({required this.enabled});

  @override
  Widget build(BuildContext context) {
    final color = enabled ? AppColors.success : AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            enabled ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            enabled ? 'Enabled' : 'Disabled',
            style: AppTextStyles.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mon–Sun chips: which weekdays the slots apply to (0 = Monday).
class OpenDaysPicker extends StatelessWidget {
  final Set<int> openDays;
  final ValueChanged<int> onToggle;

  const OpenDaysPicker({
    super.key,
    required this.openDays,
    required this.onToggle,
  });

  static const _short = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var d = 0; d < 7; d++)
          FilterChip(
            key: Key('open-day-$d'),
            label: Text(_short[d]),
            selected: openDays.contains(d),
            showCheckmark: false,
            selectedColor: AppColors.primary,
            backgroundColor: AppColors.surface,
            side: const BorderSide(color: AppColors.primary),
            labelStyle: AppTextStyles.labelLarge.copyWith(
              color: openDays.contains(d)
                  ? AppColors.surface
                  : AppColors.primary,
            ),
            onSelected: (_) => onToggle(d),
          ),
      ],
    );
  }
}

/// One Additional Options row: icon, title, subtitle, then a chevron or a switch.
class OptionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? color;

  const OptionRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: scheduleCardDecoration(color: color ?? AppColors.surface),
          child: Row(
            children: [
              Icon(icon, size: 40, color: AppColors.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.titleMedium.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: AppTextStyles.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing ??
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.primary,
                    size: 30,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
