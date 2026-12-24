import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import 'help_articles.dart';

/// A static Help Center page (no API: the copy lives in [HelpArticles]).
class HelpArticlePage extends StatelessWidget {
  final HelpArticle article;

  const HelpArticlePage({super.key, required this.article});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PartnerAppBar(title: article.title),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        itemCount: article.sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: 18),
        itemBuilder: (context, i) {
          final section = article.sections[i];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                section.heading,
                style: AppTextStyles.titleMedium.copyWith(
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 6),
              Text(section.body, style: AppTextStyles.bodyMedium),
            ],
          );
        },
      ),
    );
  }
}
