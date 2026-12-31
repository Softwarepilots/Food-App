import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';

/// The floating "N Items · ₹X  View Cart" bar on a restaurant's menu. It sits above the
/// phone's navigation buttons (never under them, where a tap meant for the menu opened the
/// cart), takes its own space so it never covers a dish, and bumps the count on each ADD so
/// the customer sees it worked and carries on choosing. Only the "View Cart" button opens the
/// cart: a thumb resting on or scrolling past the rest of the bar does nothing. [hidden] slides
/// it away while the menu scrolls down (the screen decides).
class MenuCartBar extends StatelessWidget {
  final int itemCount;
  final double subtotal;
  final bool hidden;
  final VoidCallback onViewCart;

  const MenuCartBar({
    super.key,
    required this.itemCount,
    required this.subtotal,
    required this.onViewCart,
    this.hidden = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: hidden ? const SizedBox(width: double.infinity) : _bar(context),
    );
  }

  Widget _bar(BuildContext context) {
    final items = '$itemCount Item${itemCount == 1 ? '' : 's'}';
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Material(
          color: AppColors.primary,
          elevation: 6,
          shadowColor: AppColors.primaryDeep,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Semantics(
            container: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.surface.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.shopping_bag_outlined,
                      color: AppColors.secondary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          transitionBuilder: (child, animation) =>
                              ScaleTransition(
                                scale: Tween(
                                  begin: 0.8,
                                  end: 1.0,
                                ).animate(animation),
                                alignment: Alignment.centerLeft,
                                child: FadeTransition(
                                  opacity: animation,
                                  child: child,
                                ),
                              ),
                          child: Text(
                            '$items added',
                            key: ValueKey(itemCount),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.titleMedium.copyWith(
                              color: AppColors.surface,
                            ),
                          ),
                        ),
                        Text(
                          Formatters.currency(subtotal),
                          maxLines: 1,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.surface.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: onViewCart,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.secondary,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'View Cart',
                          style: AppTextStyles.labelLarge.copyWith(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward,
                          color: AppColors.primaryDark,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
