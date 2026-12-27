import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/legal_documents.dart';
import '../widgets/terms_agreement_card.dart';

/// One policy page (`/legal/<id>`). With [askToAccept] (`RoutePaths.termsAcceptance`, the
/// Terms & Conditions) it ends with the agreement card and an "Accept & Continue" button
/// that pops `true` once both boxes are ticked; Phone Entry won't send the OTP until then.
// The caller then sends LegalDetails.version as #66's `terms_version`, and the server
// records who accepted which version, when, and from which IP (terms_acceptances, 0013).
class LegalPageScreen extends StatefulWidget {
  final LegalDocument document;
  final bool askToAccept;

  const LegalPageScreen({
    super.key,
    required this.document,
    this.askToAccept = false,
  });

  @override
  State<LegalPageScreen> createState() => _LegalPageScreenState();
}

class _LegalPageScreenState extends State<LegalPageScreen> {
  late final List<AgreementCheck> _checks = [
    const AgreementCheck(
      'I have read and agree to Garuda\'s Terms & Conditions.',
    ),
    AgreementCheck(
      'I have read and agree to Garuda\'s Privacy Policy.',
      onRead: () => context.push(RoutePaths.legalPage(customerPrivacy.id)),
    ),
  ];
  late final List<bool> _ticked = List.filled(_checks.length, false);

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    return Scaffold(
      appBar: AppBar(title: Text(document.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          Text(
            'Version ${LegalDetails.version} · Effective ${LegalDetails.effectiveDate}',
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          for (final section in document.sections) ...[
            Text(
              section.heading,
              style: AppTextStyles.titleMedium.copyWith(
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(section.body, style: AppTextStyles.bodyMedium),
            const SizedBox(height: 18),
          ],
          if (widget.askToAccept) ...[
            const SizedBox(height: 6),
            TermsAgreementCard(
              checks: _checks,
              values: _ticked,
              onChanged: (i, value) => setState(() => _ticked[i] = value),
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Accept & Continue',
              onPressed: _ticked.every((t) => t)
                  ? () => context.pop(true)
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}
