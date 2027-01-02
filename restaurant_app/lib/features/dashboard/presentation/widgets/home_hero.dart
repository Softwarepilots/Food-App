import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../restaurant/data/models/restaurant_model.dart';

/// What the restaurant photo's menu opens.
enum HomeHeroMenu { restaurantDetails, settings }

/// Home's top section from the design: the Garuda logo, the notifications bell and the
/// restaurant photo over the chef artwork (`partner_home_hero.jpg`, the design with its
/// status bar, bell, photo and text removed), then "Welcome Back!", the restaurant's name,
/// its status and city drawn live on top.
///
/// The status pill is also the open/closed switch (#34): tapping it flips "accepting orders".
/// Positions are fractions of the 738 x 420 artwork so it scales with the screen width.
class HomeHero extends StatelessWidget {
  final RestaurantModel? restaurant;
  final int unreadCount;
  final bool isToggling;
  final ValueChanged<bool> onAcceptingChanged;
  final VoidCallback onNotifications;
  final ValueChanged<HomeHeroMenu> onMenu;

  const HomeHero({
    super.key,
    required this.restaurant,
    required this.unreadCount,
    required this.isToggling,
    required this.onAcceptingChanged,
    required this.onNotifications,
    required this.onMenu,
  });

  static const double _artWidth = 738;
  static const double _artHeight = 420;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: AppColors.background,
      child: Column(
        children: [
          // The artwork starts below the status bar; its top colour fills the strip above.
          Container(height: topInset, color: AppColors.heroTop),
          LayoutBuilder(
            builder: (context, constraints) {
              final s = constraints.maxWidth / _artWidth;
              return SizedBox(
                width: constraints.maxWidth,
                height: _artHeight * s,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Image.asset(
                        'assets/images/partner_home_hero.jpg',
                        fit: BoxFit.fill,
                      ),
                    ),
                    // Evens out the kitchen behind the text and keeps it readable; faded at the top and
                    // bottom too so it has no hard edge.
                    Positioned(
                      left: 0,
                      top: 205 * s,
                      width: 520 * s,
                      height: 195 * s,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (rect) => LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            AppColors.surface.withValues(alpha: 0),
                            AppColors.surface,
                            AppColors.surface,
                            AppColors.surface.withValues(alpha: 0),
                          ],
                          stops: const [0, 0.3, 0.75, 1],
                        ).createShader(rect),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.primaryDark.withValues(alpha: 0.7),
                                AppColors.primaryDark.withValues(alpha: 0),
                              ],
                              stops: const [0.55, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Fades the artwork's cream edge into the page background.
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 16 * s,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              AppColors.background.withValues(alpha: 0),
                              AppColors.background,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 500 * s,
                      top: 30 * s,
                      child: _Bell(
                        count: unreadCount,
                        onTap: onNotifications,
                        size: 44 * s,
                      ),
                    ),
                    Positioned(
                      right: 24 * s,
                      top: 34 * s,
                      child: _RestaurantPhoto(
                        imageUrl: restaurant?.coverImageUrl,
                        scale: s,
                        onSelected: onMenu,
                      ),
                    ),
                    Positioned(
                      left: 30 * s,
                      top: 246 * s,
                      width: 470 * s,
                      child: _Greeting(
                        restaurant: restaurant,
                        scale: s,
                        isToggling: isToggling,
                        onAcceptingChanged: onAcceptingChanged,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Bell extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  final double size;

  const _Bell({required this.count, required this.onTap, required this.size});

  @override
  Widget build(BuildContext context) {
    final iconSize = size.clamp(22.0, 34.0);
    return IconButton(
      tooltip: 'Notifications',
      onPressed: onTap,
      icon: Badge(
        isLabelVisible: count > 0,
        backgroundColor: AppColors.error,
        label: Text(
          count > 99 ? '99+' : '$count',
          style: AppTextStyles.caption.copyWith(
            color: AppColors.surface,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Icon(
          Icons.notifications_none_rounded,
          color: AppColors.secondary,
          size: iconSize,
        ),
      ),
    );
  }
}

/// The restaurant's photo in a gold frame with a chevron; its menu replaces the old header's
/// Settings button.
class _RestaurantPhoto extends StatelessWidget {
  final String? imageUrl;
  final double scale;
  final ValueChanged<HomeHeroMenu> onSelected;

  const _RestaurantPhoto({
    required this.imageUrl,
    required this.scale,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final h = (70 * scale).clamp(34.0, 52.0);
    final hasPhoto = imageUrl != null && imageUrl!.isNotEmpty;
    return PopupMenuButton<HomeHeroMenu>(
      tooltip: 'Restaurant menu',
      onSelected: onSelected,
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: HomeHeroMenu.restaurantDetails,
          child: Text('Restaurant details'),
        ),
        PopupMenuItem(value: HomeHeroMenu.settings, child: Text('Settings')),
      ],
      child: Container(
        height: h,
        padding: const EdgeInsets.only(right: 4),
        decoration: BoxDecoration(
          color: AppColors.primaryDeep.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(h / 3),
          border: Border.all(color: AppColors.secondary, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(3),
              child: hasPhoto
                  ? AppNetworkImage(
                      url: imageUrl,
                      width: h * 1.05,
                      height: h - 6,
                      borderRadius: BorderRadius.circular(h / 4),
                    )
                  : SizedBox(
                      width: h * 1.05,
                      height: h - 6,
                      child: Icon(
                        Icons.storefront_rounded,
                        color: AppColors.secondary,
                        size: h * 0.55,
                      ),
                    ),
            ),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              color: AppColors.secondary,
              size: h * 0.45,
            ),
          ],
        ),
      ),
    );
  }
}

class _Greeting extends StatelessWidget {
  final RestaurantModel? restaurant;
  final double scale;
  final bool isToggling;
  final ValueChanged<bool> onAcceptingChanged;

  const _Greeting({
    required this.restaurant,
    required this.scale,
    required this.isToggling,
    required this.onAcceptingChanged,
  });

  @override
  Widget build(BuildContext context) {
    final r = restaurant;
    final city = r == null ? '' : (r.city.isNotEmpty ? r.city : r.addressLine);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Welcome Back!',
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.surface,
            fontWeight: FontWeight.w600,
            fontSize: (26 * scale).clamp(12.0, 18.0),
          ),
        ),
        SizedBox(height: 2 * scale),
        Row(
          children: [
            Flexible(
              child: Text(
                r?.name ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.titleLarge.copyWith(
                  color: AppColors.surface,
                  fontWeight: FontWeight.w800,
                  fontSize: (34 * scale).clamp(16.0, 24.0),
                ),
              ),
            ),
            if (r != null) ...[
              const SizedBox(width: 8),
              StatusPill(
                restaurant: r,
                isToggling: isToggling,
                onChanged: onAcceptingChanged,
              ),
            ],
          ],
        ),
        if (city.isNotEmpty) ...[
          SizedBox(height: 6 * scale),
          Row(
            children: [
              Icon(
                Icons.location_on_rounded,
                color: AppColors.secondary,
                size: (28 * scale).clamp(14.0, 20.0),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  city,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.surface,
                    fontSize: (24 * scale).clamp(12.0, 15.0),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// "Active" / "Offline" / approval state. When approved, tapping it opens or closes the
/// restaurant for new orders (#34), as the old status card's switch did.
class StatusPill extends StatelessWidget {
  final RestaurantModel restaurant;
  final bool isToggling;
  final ValueChanged<bool> onChanged;

  const StatusPill({
    super.key,
    required this.restaurant,
    required this.isToggling,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final approved = restaurant.isApproved;
    final online = approved && restaurant.isAcceptingOrders;
    // Switched on but outside today's business hours: customers see "Closed", so say so here.
    final outsideHours = online && restaurant.displayStatus == 'closed';
    // Additional Options (#133): say why it's closed instead of "Outside hours".
    final now = DateTime.now();
    final closedFor = restaurant.closedUntil?.isAfter(now) ?? false;
    final busy = restaurant.busyUntil?.isAfter(now) ?? false;
    final (label, color, icon) = !approved
        ? (
            restaurant.displayStatus.isNotEmpty
                ? restaurant.displayStatus
                : 'Pending',
            AppColors.warning,
            Icons.hourglass_top_rounded,
          )
        : online && closedFor
        ? ('Temporarily closed', AppColors.warning, Icons.pause_circle_rounded)
        : online && busy
        ? ('Busy', AppColors.warning, Icons.bolt_rounded)
        : outsideHours
        ? ('Outside hours', AppColors.warning, Icons.schedule_rounded)
        : online
        ? ('Active', AppColors.success, Icons.check_circle_rounded)
        : (
            'Offline',
            AppColors.textSecondary,
            Icons.pause_circle_filled_rounded,
          );
    return Semantics(
      button: approved,
      label: approved
          ? (outsideHours
                ? 'Outside business hours, customers see Closed. Tap to stop taking orders'
                : online
                ? 'Active. Tap to stop taking orders'
                : 'Offline. Tap to start taking orders')
          : label,
      child: InkWell(
        onTap: approved && !isToggling ? () => onChanged(!online) : null,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.surface.withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isToggling)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.surface,
                  ),
                )
              else
                Icon(icon, size: 14, color: AppColors.surface),
              const SizedBox(width: 4),
              Text(
                label,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.surface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
