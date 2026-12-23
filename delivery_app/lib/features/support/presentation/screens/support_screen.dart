import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import '../widgets/support_faqs.dart';
import '../widgets/support_hero.dart';
import '../widgets/support_option_tile.dart';

/// Support tab. Every channel hands off to the phone's own apps (WhatsApp, dialer, SMS),
/// so there is no support backend to build or keep running.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  /// wa.me wants the number as digits only (country code, no "+" or spaces).
  static Uri whatsAppUri() => Uri.parse(
    'https://wa.me/${AppConstants.supportPhone.replaceAll(RegExp(r'[^0-9]'), '')}',
  );

  static Uri callUri() => Uri(scheme: 'tel', path: AppConstants.supportPhone);

  /// A plain SMS keeps "Raise a Ticket" working without an internet connection. The body is
  /// percent-encoded by hand: `queryParameters` turns spaces into "+", which SMS apps show as-is.
  static Uri ticketUri() => Uri(
    scheme: 'sms',
    path: AppConstants.supportPhone,
    query: 'body=${Uri.encodeComponent('Ticket: ')}',
  );

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  bool _showFaqs = false;

  Future<void> _open(Uri uri, String what) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Could not open $what. Call ${AppConstants.supportPhoneDisplay}.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const PilotAppBar(title: 'Support'),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          const SupportHero(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SupportOptionTile(
                  icon: Icons.chat_rounded,
                  title: 'Live Chat',
                  subtitle: 'Chat with support team on WhatsApp',
                  onTap: () => _open(SupportScreen.whatsAppUri(), 'WhatsApp'),
                ),
                const SizedBox(height: 12),
                SupportOptionTile(
                  icon: Icons.call_rounded,
                  title: 'Call Support',
                  subtitle: AppConstants.supportPhoneDisplay,
                  onTap: () => _open(SupportScreen.callUri(), 'the dialer'),
                ),
                const SizedBox(height: 12),
                SupportOptionTile(
                  icon: Icons.help_rounded,
                  title: 'FAQs',
                  subtitle: 'Find answers quickly',
                  trailing: Icon(
                    _showFaqs
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.textSecondary,
                  ),
                  onTap: () => setState(() => _showFaqs = !_showFaqs),
                ),
                if (_showFaqs) ...[
                  const SizedBox(height: 8),
                  const SupportFaqs(),
                ],
                const SizedBox(height: 12),
                SupportOptionTile(
                  icon: Icons.assignment_rounded,
                  title: 'Raise a Ticket',
                  subtitle: 'Report an issue by SMS',
                  onTap: () => _open(SupportScreen.ticketUri(), 'messages'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
