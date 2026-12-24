import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../widgets/help_article_page.dart';
import '../widgets/help_articles.dart';

/// Help Center: short static guides about how this app works, plus a way to Support.
/// There is no help-content API, so the guides are pushed as plain pages, not routes.
class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  void _open(BuildContext context, HelpArticle article) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HelpArticlePage(article: article),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const PartnerAppBar(title: 'Help Center'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          MenuCard(
            children: [
              MenuRow(
                icon: Icons.help_outline_rounded,
                title: 'FAQs',
                onTap: () => _open(context, HelpArticles.faqs),
              ),
              MenuRow(
                icon: Icons.receipt_long_outlined,
                title: 'How to Manage Orders',
                onTap: () => _open(context, HelpArticles.manageOrders),
              ),
              MenuRow(
                icon: Icons.restaurant_menu_rounded,
                title: 'Menu Guidelines',
                onTap: () => _open(context, HelpArticles.menuGuidelines),
              ),
              MenuRow(
                icon: Icons.headset_mic_outlined,
                title: 'Contact Us',
                onTap: () => context.push(RoutePaths.support),
              ),
              MenuRow(
                icon: Icons.info_outline_rounded,
                title: 'About Garuda',
                onTap: () => _open(context, HelpArticles.about),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
