import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import '../../../auth/data/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/models/partner_profile_model.dart';
import '../../data/models/rider_document_model.dart';
import '../providers/partner_provider.dart';
import '../providers/rider_documents_provider.dart';
import '../widgets/bank_account_form.dart';
import '../widgets/personal_details_form.dart';
import '../widgets/profile_header.dart';
import '../widgets/profile_sheet.dart';

/// My Profile: who the Pilot is (#7), their partner profile (#37) and KYC files (#58).
/// Going online lives on Home now, and logout in Settings / More.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(myPartnerProfileProvider);
    final user = ref.watch(authProvider).user;

    final Widget body;
    if (profileAsync.hasValue && profileAsync.value != null && user != null) {
      body = _ProfileBody(profile: profileAsync.value!, user: user);
    } else if (profileAsync.hasError) {
      body = ErrorView(
        failure: Failure.fromException(profileAsync.error!),
        onRetry: () => ref.read(myPartnerProfileProvider.notifier).refresh(),
      );
    } else if (profileAsync.isLoading) {
      body = const LoadingIndicator();
    } else {
      body = const ErrorView(failure: Failure('Profile not found.'));
    }

    return Scaffold(
      appBar: const PilotAppBar(title: 'My Profile'),
      body: body,
    );
  }
}

class _ProfileBody extends ConsumerWidget {
  final PartnerProfileModel profile;
  final UserModel user;

  const _ProfileBody({required this.profile, required this.user});

  void _openPersonal(BuildContext context) => showProfileSheet(
    context,
    title: 'Personal Details',
    child: PersonalDetailsForm(user: user),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watched here as well as in the sheet, so the licence status is usually loaded before
    // the sheet opens and doesn't flash "Checking…".
    ref.watch(riderDocumentsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(riderDocumentsProvider);
        await ref.read(myPartnerProfileProvider.notifier).refresh();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        children: [
          ProfileHeader(
            fullName: user.fullName,
            pilotCode: user.pilotCode,
            isVerified: profile.isVerified,
          ),
          const SizedBox(height: 24),
          MenuCard(
            children: [
              MenuRow(
                icon: Icons.person_rounded,
                title: 'Personal Details',
                onTap: () => _openPersonal(context),
              ),
              MenuRow(
                icon: Icons.two_wheeler_rounded,
                title: 'Vehicle Details',
                onTap: () => showProfileSheet(
                  context,
                  title: 'Vehicle Details',
                  child: _ReadOnlyDetails(
                    lines: [
                      ProfileDetailLine(
                        label: 'Vehicle type',
                        value: profile.vehicleType.label,
                      ),
                      ProfileDetailLine(
                        label: 'Vehicle number',
                        value: profile.vehicleNumber,
                      ),
                    ],
                  ),
                ),
              ),
              MenuRow(
                icon: Icons.badge_rounded,
                title: 'License Details',
                onTap: () => showProfileSheet(
                  context,
                  title: 'License Details',
                  child: _LicenceDetails(profile: profile),
                ),
              ),
              MenuRow(
                icon: Icons.account_balance_rounded,
                title: 'Bank Account',
                subtitle: 'Bank account and UPI ID for payouts',
                onTap: () => showProfileSheet(
                  context,
                  title: 'Bank Account',
                  child: BankAccountForm(isVerified: profile.isVerified),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          AppButton(
            label: 'Update Profile',
            onPressed: () => _openPersonal(context),
          ),
        ],
      ),
    );
  }
}

/// License number plus whether the driving licence file (#58) is on the server.
class _LicenceDetails extends ConsumerWidget {
  final PartnerProfileModel profile;

  const _LicenceDetails({required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final documents = ref.watch(riderDocumentsProvider);
    final hasLicence =
        documents.valueOrNull?.any(
          (d) => d.type == RiderDocumentType.drivingLicence,
        ) ??
        false;
    final String status;
    if (documents.hasValue) {
      status = hasLicence
          ? (profile.isVerified ? 'Verified' : 'Under review')
          : 'Not uploaded';
    } else if (documents.hasError) {
      status = 'Could not load the status';
    } else {
      status = 'Checking…';
    }
    return _ReadOnlyDetails(
      lines: [
        ProfileDetailLine(
          label: 'License number',
          value: profile.licenseNumber,
        ),
        ProfileDetailLine(
          label: 'Driving licence document',
          value: status,
          trailing: documents.hasValue
              ? DocumentStatusChip(uploaded: hasLicence)
              : null,
        ),
      ],
    );
  }
}

/// Vehicle and licence details can't be edited in the app: an admin verified them, so a
/// change has to go through Support.
class _ReadOnlyDetails extends StatelessWidget {
  final List<Widget> lines;

  const _ReadOnlyDetails({required this.lines});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...lines,
        const SizedBox(height: 4),
        Text(
          'To change these details, contact Support.',
          style: AppTextStyles.caption,
        ),
      ],
    );
  }
}
