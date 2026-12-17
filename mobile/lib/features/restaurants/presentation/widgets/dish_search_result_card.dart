import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../menu/data/models/food_model.dart';
import '../../../menu/presentation/widgets/veg_indicator.dart';

/// A dish matched by name across every restaurant's menu — shown above the
/// restaurant list while the search box has text, Swiggy-style, so a search
/// for a dish ("biryani") surfaces the dish itself, not just restaurants
/// whose *name* happens to contain the term.
class DishSearchResultCard extends StatelessWidget {
  final FoodSearchResultModel result;
  final VoidCallback onTap;

  const DishSearchResultCard({super.key, required this.result, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final food = result.food;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 150,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, 2))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 1.4,
              child: AppNetworkImage(url: food.displayImageUrl, width: double.infinity, height: double.infinity),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      VegIndicator(isVeg: food.isVeg, size: 11),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          food.name,
                          style: AppTextStyles.bodySmall.copyWith(fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    result.restaurantName,
                    style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    Formatters.currency(food.pricing.finalPrice),
                    style: AppTextStyles.bodySmall.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
