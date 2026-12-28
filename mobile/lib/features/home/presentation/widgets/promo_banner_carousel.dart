import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../data/models/banner_model.dart';
import '../providers/banner_repository_provider.dart';

/// Home screen promo carousel, server-driven via `GET /banners/` (#58). Hides itself on
/// loading/error/empty rather than showing a placeholder — it's a promo strip, not content
/// the user is waiting on, mirroring how the category chips handle the same states.
class PromoBannerCarousel extends ConsumerStatefulWidget {
  /// A tap on a banner that has a link (the admin picks it per banner).
  final ValueChanged<BannerModel> onBannerTap;

  const PromoBannerCarousel({super.key, required this.onBannerTap});

  @override
  ConsumerState<PromoBannerCarousel> createState() => _PromoBannerCarouselState();
}

class _PromoBannerCarouselState extends ConsumerState<PromoBannerCarousel> {
  final _controller = PageController(viewportFraction: 0.92);
  Timer? _timer;
  int _page = 0;

  void _startAutoScroll() {
    _timer ??= Timer.periodic(const Duration(seconds: 4), (_) {
      final count = ref.read(bannersProvider).value?.length ?? 0;
      if (!mounted || count == 0) return;
      final next = (_page + 1) % count;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bannersAsync = ref.watch(bannersProvider);
    return bannersAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (error, _) => const SizedBox.shrink(),
      data: (banners) {
        if (banners.isEmpty) return const SizedBox.shrink();
        _startAutoScroll();
        return _Carousel(
          banners: banners,
          controller: _controller,
          page: _page,
          onPageChanged: (index) => setState(() => _page = index),
          onBannerTap: widget.onBannerTap,
        );
      },
    );
  }
}

class _Carousel extends StatelessWidget {
  final List<BannerModel> banners;
  final PageController controller;
  final int page;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<BannerModel> onBannerTap;

  const _Carousel({
    required this.banners,
    required this.controller,
    required this.page,
    required this.onPageChanged,
    required this.onBannerTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 132,
          child: PageView.builder(
            controller: controller,
            itemCount: banners.length,
            onPageChanged: onPageChanged,
            itemBuilder: (context, index) {
              final banner = banners[index];
              final tile = _BannerTile(banner: banner);
              if (!banner.hasLink) return tile;
              return GestureDetector(onTap: () => onBannerTap(banner), child: tile);
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < banners.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == page ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == page ? AppColors.primary : AppColors.divider,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _BannerTile extends StatelessWidget {
  final BannerModel banner;

  const _BannerTile({required this.banner});

  @override
  Widget build(BuildContext context) {
    final hasImage = banner.imageUrl != null && banner.imageUrl!.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Container(
        decoration: BoxDecoration(
          gradient: hasImage
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [banner.color, Color.lerp(banner.color, Colors.black, 0.35)!],
                ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(color: banner.color.withValues(alpha: 0.3), blurRadius: 14, offset: const Offset(0, 6)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (hasImage)
              Positioned.fill(child: AppNetworkImage(url: banner.imageUrl))
            else
              Positioned(
                right: -10,
                bottom: -10,
                child: Icon(iconForBanner(banner.iconName), size: 110, color: Colors.white.withValues(alpha: 0.14)),
              ),
            if (hasImage)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Colors.black.withValues(alpha: 0.45), Colors.black.withValues(alpha: 0.1)],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(banner.title, style: AppTextStyles.titleLarge.copyWith(color: Colors.white, height: 1.25)),
                  if (banner.subtitle != null && banner.subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(banner.subtitle!, style: AppTextStyles.bodySmall.copyWith(color: AppColors.secondary)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
