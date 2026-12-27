import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import '../../data/legal_documents.dart';
import '../widgets/terms_agreement_card.dart';

/// Terms & Conditions / Privacy Policy. Opened with Navigator.push from Settings and from
/// Register (they have no deep link, so they need no route). [LegalPageScreen.acceptTerms]
/// adds the agreement card and an "Accept & Continue" button that pops `true` once every
/// box is ticked; Register won't send the OTP until then.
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

  const LegalPageScreen.terms({super.key})
    : document = pilotTerms,
      askToAccept = false;

  const LegalPageScreen.privacy({super.key})
    : document = pilotPrivacy,
      askToAccept = false;

  const LegalPageScreen.acceptTerms({super.key})
    : document = pilotTerms,
      askToAccept = true;

  @override
  State<LegalPageScreen> createState() => _LegalPageScreenState();
}

class _LegalPageScreenState extends State<LegalPageScreen> {
  late final List<AgreementCheck> _checks = [
    const AgreementCheck(
      'I have read and agree to Garuda\'s Delivery Partner Terms & Conditions.',
    ),
    AgreementCheck(
      'I have read and agree to Garuda\'s Privacy Policy.',
      onRead: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const LegalPageScreen.privacy(),
        ),
      ),
    ),
    const AgreementCheck(
      'I confirm the details and documents I provide are accurate and I will keep them up to date.',
    ),
  ];
  late final List<bool> _ticked = List.filled(_checks.length, false);

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    return Scaffold(
      appBar: PilotAppBar(title: document.title),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          if (document.subtitle != null) ...[
            Text(document.subtitle!, style: AppTextStyles.caption),
            const SizedBox(height: 16),
          ],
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
                  ? () => Navigator.of(context).pop(true)
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}
