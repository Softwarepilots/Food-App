/// The Garuda Pilot legal texts shown on the Terms & Conditions / Privacy Policy pages and
/// accepted on Register. The terms are the "Delivery Partner Terms & Conditions" draft
/// (Dec 2026, version [LegalDetails.version]); the privacy notice is the short summary the
/// app has shipped with, since that draft only refers to a separate Partner Privacy Notice.
library;

/// One heading and its text. Paragraphs in [body] are separated by a blank line.
class LegalSection {
  final String heading;
  final String body;

  const LegalSection(this.heading, this.body);
}

class LegalDocument {
  final String title;

  /// Shown under the title, e.g. "Version 1.0 · Effective [date]".
  final String? subtitle;
  final List<LegalSection> sections;

  const LegalDocument({
    required this.title,
    required this.sections,
    this.subtitle,
  });
}

/// The business details the drafts leave blank, in one place.
// ponytail: fill these in (and have the texts reviewed by a lawyer, as the drafts say)
// before publishing to the stores. Until then the pages show the bracketed placeholders.
class LegalDetails {
  LegalDetails._();

  static const String version = '1.0';
  static const String effectiveDate = '[Insert effective date]';
  static const String legalName = '[Insert registered legal name]';
  static const String registeredAddress = '[Insert registered office address]';
  static const String supportPhone = '[Insert partner support phone]';
  static const String supportEmail = '[Insert partner support email]';
  static const String grievanceContact =
      '[Insert Partner Grievance Contact name / designation]';
  static const String grievanceEmailPhone = '[Insert grievance email / phone]';
  static const String payoutCycle = '[Insert payout schedule and cut-off]';
}

const LegalDocument pilotTerms = LegalDocument(
  title: 'Terms & Conditions',
  subtitle:
      'Delivery Partner Terms & Conditions · Version ${LegalDetails.version} · '
      'Effective ${LegalDetails.effectiveDate}',
  sections: [
    LegalSection(
      '1. Agreement and acceptance',
      '1.1 These Delivery Partner Terms & Conditions ("Agreement") govern access to and use of the '
          'Garuda Delivery Partner application ("Rider App") and delivery-related services facilitated '
          'by Garuda Food Delivery ("Garuda", "we", "us" or "our").\n\n'
          '1.2 By registering, accepting an order or using the Rider App, the delivery partner '
          '("Partner", "you" or "your") confirms that they have read and accepted this Agreement, the '
          'applicable privacy notice and any operational policies displayed in the app.\n\n'
          '1.3 If you do not agree, do not register or use the Rider App. A copy of the applicable '
          'terms should be made available to the Partner in a form that can be saved or downloaded.',
    ),
    LegalSection(
      '2. Nature of relationship',
      '2.1 Garuda operates a technology marketplace connecting customers with independent '
          'restaurants and facilitating delivery through delivery partners. The Partner uses the '
          'platform to receive and complete delivery opportunities.\n\n'
          '2.2 The intended arrangement is a platform-based delivery partner arrangement. The legal '
          'classification of the relationship will depend on the actual working arrangement and '
          'applicable law; this document does not override any statutory rights or obligations.\n\n'
          '2.3 Nothing in this Agreement is intended to waive rights that cannot lawfully be waived, or '
          'to exclude any employment, social-security, insurance or other protection that may apply '
          'under law.',
    ),
    LegalSection(
      '3. Eligibility and onboarding',
      '3.1 The Partner must meet the minimum legal age and eligibility requirements applicable to '
          'delivery work in the operating location.\n\n'
          '3.2 The Partner must provide accurate identity, contact, address, bank-account and vehicle '
          'information reasonably required for onboarding and lawful operations.\n\n'
          '3.3 The Partner may be asked to submit identity and address proof, a valid driving licence '
          'where required, vehicle registration, insurance and other legally required documents.\n\n'
          '3.4 The Partner must keep submitted documents valid and update Garuda promptly when any '
          'information changes.\n\n'
          '3.5 Garuda may conduct reasonable verification checks, subject to applicable law and privacy '
          'requirements.',
    ),
    LegalSection(
      '4. Account, identity and verification',
      '4.1 The Rider App account is personal to the approved Partner and must not be shared, rented, '
          'transferred or operated by an unauthorised person.\n\n'
          '4.2 The Partner must protect login credentials and OTPs. Garuda staff will not ask for '
          'banking PINs, UPI PINs or passwords.\n\n'
          '4.3 The Partner must use their own verified account and must not create duplicate or '
          'misleading accounts to obtain orders or incentives.\n\n'
          '4.4 Garuda may request reasonable re-verification to protect customers, restaurants, '
          'Partners and the platform.',
    ),
    LegalSection(
      '5. Delivery partner responsibilities',
      '5.1 Treat customers, restaurant staff, other delivery partners and Garuda support personnel '
          'respectfully and professionally.\n\n'
          '5.2 Collect the correct order and check the order identifier before leaving the restaurant. '
          'Do not open food packaging unless required for a lawful safety or verification reason.\n\n'
          '5.3 Use suitable food-delivery bags and handle food carefully to reduce spills, '
          'contamination or damage.\n\n'
          '5.4 Follow the in-app route and delivery instructions while complying with traffic laws and '
          'safe driving practices.\n\n'
          '5.5 Keep the registered mobile number reachable during an active delivery and promptly '
          'report delays, address problems, accidents or order issues.\n\n'
          '5.6 Do not demand extra money from customers beyond the amount shown as payable, and do not '
          'solicit tips. Customers may provide voluntary tips through an authorised channel.\n\n'
          '5.7 Do not consume, use, damage, substitute or retain any customer order or restaurant '
          'property.',
    ),
    LegalSection(
      '6. Order assignment and acceptance',
      '6.1 Order offers may be assigned based on location, availability, service conditions and '
          'platform allocation rules.\n\n'
          '6.2 Before accepting an order, review the information shown in the Rider App, including '
          'pickup location, delivery destination or area, estimated distance and applicable earnings '
          'where displayed.\n\n'
          '6.3 Accept only orders you can reasonably and safely complete. Do not accept an order with '
          'the intention of abandoning it, delaying it without reason or diverting it for personal '
          'use.\n\n'
          '6.4 If an emergency, vehicle problem, safety concern or other genuine issue arises after '
          'acceptance, contact Garuda support promptly and follow the instructions provided.\n\n'
          '6.5 Order acceptance, rejection, cancellation and completion metrics must be applied '
          'transparently. Any incentive or access condition based on such metrics must be disclosed in '
          'advance and must be consistent with applicable law.',
    ),
    LegalSection(
      '7. Delivery procedure and proof of delivery',
      '7.1 Collect the order from the correct restaurant and verify the order ID or other '
          'collection code.\n\n'
          '7.2 Keep the order secure during transit and deliver it to the customer at the authorised '
          'address or handover point.\n\n'
          '7.3 Use the app\'s authorised delivery confirmation process, such as customer OTP, '
          'confirmation button or other approved proof of delivery.\n\n'
          '7.4 Never mark an order delivered before actual handover. Do not use another person\'s OTP '
          'or fabricate delivery evidence.\n\n'
          '7.5 If the customer cannot be reached, follow the app\'s customer-unavailable process and '
          'contact support. Do not abandon food in an unsafe or unauthorised place.\n\n'
          '7.6 Return, disposal or other handling of an undelivered order must follow support '
          'instructions and applicable food-safety requirements.',
    ),
    LegalSection(
      '8. Earnings, delivery fees and payouts',
      '8.1 The Partner\'s delivery earnings will be calculated using the rate card, distance bands, '
          'applicable adjustments and other payment terms displayed in the Rider App or a separately '
          'accepted earnings schedule.\n\n'
          '8.2 Before accepting a delivery opportunity, the app should display the relevant earning '
          'information or explain how the amount will be calculated.\n\n'
          '8.3 Any rain, peak-time, waiting-time, distance or other additional payment will apply only '
          'as stated in the current rate card or offer displayed to the Partner.\n\n'
          '8.4 Payouts will be made to the verified bank account or other authorised payout method '
          'according to the payout cycle communicated by Garuda (${LegalDetails.payoutCycle}). Bank '
          'processing times may vary.\n\n'
          '8.5 The Partner should review the earnings statement and promptly raise discrepancies with '
          'the order ID, date and relevant details.\n\n'
          '8.6 Any lawful tax withholding, statutory deduction or adjustment must be explained in the '
          'earnings statement and handled according to applicable law.\n\n'
          '8.7 Garuda will not make arbitrary or undisclosed deductions. Any permitted recovery for a '
          'verified loss, cash shortfall or other issue must follow a fair review process and '
          'applicable law.',
    ),
    LegalSection(
      '9. Incentives and minimum guarantees',
      '9.1 Incentives, bonuses, minimum guarantees and promotional earnings are separate from '
          'ordinary delivery fees unless the offer expressly states otherwise.\n\n'
          '9.2 Each incentive offer must display its eligibility period, required login time (if any), '
          'completed-order threshold, service area, acceptance or cancellation conditions, payout '
          'amount and exclusions before the Partner opts in or participates.\n\n'
          '9.3 A minimum guarantee, if offered, will be payable only when the Partner satisfies the '
          'exact conditions stated in that offer. The conditions must be clear, measurable and '
          'available for later reference.\n\n'
          '9.4 Garuda should not retrospectively change the conditions of an incentive already earned. '
          'Changes to future offers will be communicated before they take effect.\n\n'
          '9.5 The Partner may raise an incentive dispute through support. Garuda will review the app '
          'login records, order records and offer terms and provide an explanation.',
    ),
    LegalSection(
      '10. Customer and restaurant conduct',
      '10.1 Maintain respectful communication and do not threaten, discriminate against, intimidate '
          'or harass customers or restaurant personnel.\n\n'
          '10.2 Do not enter private premises beyond what is reasonably necessary and authorised for '
          'delivery.\n\n'
          '10.3 Do not photograph or record customers, restaurant staff or private premises except '
          'where an authorised proof-of-delivery or safety process requires it and the law permits '
          'it.\n\n'
          '10.4 Report suspected unsafe food, tampering, harassment or unlawful conduct to Garuda '
          'support.',
    ),
    LegalSection(
      '11. Safety, vehicle and legal compliance',
      '11.1 Use a roadworthy vehicle and hold a valid driving licence, registration, insurance, '
          'permits and pollution certificate where legally required.\n\n'
          '11.2 Wear a suitable helmet where required and comply with traffic signals, speed limits, '
          'parking rules and all applicable road-safety laws.\n\n'
          '11.3 Do not use a mobile phone in a way that distracts from driving. Stop safely before '
          'interacting with the Rider App.\n\n'
          '11.4 Do not undertake deliveries while impaired by alcohol, drugs, fatigue or any condition '
          'that makes riding unsafe.\n\n'
          '11.5 Do not carry unauthorised passengers or goods while completing an order if this '
          'compromises safety, food hygiene or legal compliance.\n\n'
          '11.6 Report accidents, injuries, vehicle breakdowns and unsafe conditions as soon as '
          'reasonably possible.',
    ),
    LegalSection(
      '12. Cash collection and reconciliation',
      '12.1 Where Cash on Delivery is enabled, collect only the amount shown in the Rider App and '
          'follow the app\'s cash-handling instructions.\n\n'
          '12.2 Do not collect an additional amount, change the payable amount or claim a payment was '
          'received when it was not.\n\n'
          '12.3 Cash collected on behalf of Garuda or a Restaurant Partner must be reconciled and '
          'remitted through the approved process and within the stated timeline.\n\n'
          '12.4 Report any cash discrepancy immediately. Garuda will review the order record and '
          'available evidence before making any adjustment.',
    ),
    LegalSection(
      '13. Customer information and privacy',
      '13.1 Use customer names, phone numbers, addresses and location information only to complete '
          'the assigned delivery and provide authorised support.\n\n'
          '13.2 Do not copy, save, share, sell, publish or use customer information for personal '
          'contact, marketing or any unrelated purpose.\n\n'
          '13.3 Do not contact customers after delivery unless necessary for a legitimate order issue '
          'and permitted by Garuda.\n\n'
          '13.4 Do not disclose customer information to friends, family, other riders or unauthorised '
          'persons.\n\n'
          '13.5 Garuda may process Partner information and location data for onboarding, order '
          'allocation, safety, support, payout, fraud prevention and legal compliance in accordance '
          'with its Partner Privacy Notice.\n\n'
          '13.6 The Partner must promptly report any loss, unauthorised access or disclosure of '
          'customer or platform information.',
    ),
    LegalSection(
      '14. Prohibited conduct',
      '14.1 Fraudulent orders, fake delivery confirmations, forged documents or manipulation of GPS '
          'or app records.\n\n'
          '14.2 Account sharing, impersonation, multiple-account abuse or unauthorised access to another '
          'account.\n\n'
          '14.3 Theft, tampering, intentional damage, food substitution or unauthorised retention of an '
          'order.\n\n'
          '14.4 Threats, harassment, discrimination, violence or abusive behaviour.\n\n'
          '14.5 Demanding unauthorised payments, colluding to manipulate incentives or falsifying cash '
          'collection.\n\n'
          '14.6 Sharing customer data, screenshots or delivery details outside authorised service '
          'purposes.\n\n'
          '14.7 Unsafe riding, driving under the influence or deliberate violation of road-safety '
          'requirements.',
    ),
    LegalSection(
      '15. Complaints, accidents and support',
      '15.1 The Partner may contact Rider Support through the Rider App or the official contact '
          'details published by Garuda.\n\n'
          '15.2 For an accident or immediate danger, first seek emergency assistance and contact the '
          'relevant authorities where necessary, then notify Garuda as soon as safely possible.\n\n'
          '15.3 Report customer disputes, restaurant refusal, missing orders, damaged packaging, app '
          'errors, payment issues and safety concerns promptly.\n\n'
          '15.4 Garuda will provide a process to raise complaints about earnings, incentives, account '
          'restrictions and conduct by customers, restaurants or platform personnel.',
    ),
    LegalSection(
      '16. Suspension and deactivation',
      '16.1 Garuda may temporarily restrict access where reasonably necessary to investigate '
          'suspected fraud, safety risks, serious misconduct, document expiry or security '
          'concerns.\n\n'
          '16.2 Except where immediate action is reasonably necessary for safety, security or legal '
          'compliance, Garuda should provide notice of the concern and a reasonable opportunity for the '
          'Partner to respond.\n\n'
          '16.3 A final deactivation decision should be communicated with the reason and an appeal or '
          'review channel, subject to lawful limits.\n\n'
          '16.4 Undisputed earnings already accrued must be settled in accordance with the payout terms '
          'and applicable law. Any disputed adjustment must be reviewed fairly.\n\n'
          '16.5 The Partner may stop using the platform and request account closure, subject to '
          'completion of active deliveries, cash reconciliation and lawful record-retention '
          'requirements.',
    ),
    LegalSection(
      '17. Insurance, liability and indemnity',
      '17.1 The Partner is responsible for maintaining legally required vehicle insurance and other '
          'legally required documents.\n\n'
          '17.2 Any accident, personal accident, health, life or delivery-related insurance arranged by '
          'Garuda or a third party will apply only according to the actual policy wording, eligibility '
          'conditions, exclusions and claim procedure. Do not assume coverage exists unless confirmed '
          'in writing.\n\n'
          '17.3 Each party remains responsible for its own acts, omissions and legal obligations. '
          'Nothing in this Agreement excludes liability that cannot legally be excluded, including '
          'liability arising from fraud, wilful misconduct or statutory duties.\n\n'
          '17.4 Any indemnity obligation must be limited to losses legally attributable to the relevant '
          'party\'s breach, negligence, fraud or misconduct and must be applied subject to applicable '
          'law.',
    ),
    LegalSection(
      '18. Changes, disputes and governing law',
      '18.1 Garuda may update these terms for operational, legal or platform reasons. Material '
          'changes will be communicated through the app or another appropriate channel with an '
          'effective date.\n\n'
          '18.2 The Partner may raise a concern through Rider Support and request escalation to the '
          'designated Partner Grievance Contact.\n\n'
          '18.3 This Agreement is governed by the laws of India. Disputes will be handled by competent '
          'courts or authorities, subject to applicable law and any mandatory statutory forum.\n\n'
          '18.4 If any provision is held invalid, the remaining provisions will continue to apply to the '
          'extent legally permissible.',
    ),
    LegalSection(
      '19. Partner acknowledgement',
      '19.1 By ticking the acceptance box or otherwise electronically accepting these terms, the '
          'Partner confirms that they have had an opportunity to read and save this Agreement, '
          'understand the platform rules and agree to comply with applicable law.\n\n'
          '19.2 The Partner confirms that the information and documents supplied during onboarding are '
          'accurate and will be kept up to date.\n\n'
          '19.3 Acceptance should be recorded with the terms version, date and time, and an appropriate '
          'electronic record.',
    ),
    LegalSection(
      'Contact',
      'Legal business name: ${LegalDetails.legalName}\n'
          'Platform / brand name: Garuda Food Delivery\n'
          'Registered office address: ${LegalDetails.registeredAddress}\n'
          'Partner support phone: ${LegalDetails.supportPhone}\n'
          'Partner support email: ${LegalDetails.supportEmail}\n'
          'Partner Grievance Contact: ${LegalDetails.grievanceContact}\n'
          'Grievance email / phone: ${LegalDetails.grievanceEmailPhone}',
    ),
  ],
);

const LegalDocument pilotPrivacy = LegalDocument(
  title: 'Privacy Policy',
  sections: [
    LegalSection(
      'What we collect',
      'Your name, phone number, gender, identity and licence documents, vehicle and bank details, '
          'and your location while you are delivering an order.',
    ),
    LegalSection(
      'Why we use it',
      'To verify you, assign and track deliveries, pay your earnings and provide support.',
    ),
    LegalSection(
      'Who sees it',
      'Customers see your name and live location only for their own order. Your documents and '
          'bank details are seen only by Garuda staff.',
    ),
    LegalSection(
      'Your choices',
      'Contact support to update your details or close your account.',
    ),
  ],
);
