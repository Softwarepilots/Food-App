import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// White rounded card used on the Pilot's order pages.
BoxDecoration pilotCardDecoration() => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(18),
  boxShadow: [
    BoxShadow(
      color: AppColors.shadow,
      blurRadius: 14,
      offset: const Offset(0, 5),
    ),
  ],
);
