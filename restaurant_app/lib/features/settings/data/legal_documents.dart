/// The Garuda Partner legal texts shown on the Terms & Conditions / Privacy Policy pages and
/// accepted on Register. The terms are the "Restaurant Partner Terms & Conditions" draft
/// (Dec 2026, version [LegalDetails.version]); the privacy notice is the short summary the
/// app has shipped with, since that draft has no privacy section of its own.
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

/// The business details the draft leaves blank, in one place.
// ponytail: fill these in (and have the terms reviewed by a lawyer and CA, as the draft
// says) before publishing to the stores. Until then the pages show the bracketed placeholders.
class LegalDetails {
  LegalDetails._();

  static const String version = '1.0';
  static const String effectiveDate = '[Insert date]';
  static const String legalName = '[Insert registered legal name]';
  static const String registeredAddress = '[Insert address]';
  static const String supportContact = '[Insert phone/email]';
  static const String grievanceOfficer = '[Insert name and designation]';
  static const String grievanceEmail = '[Insert email]';
  static const String disputeWindow = '[7/15]';
  static const String noticePeriod = '[15/30]';
  static const String jurisdiction = '[Insert agreed jurisdiction]';
}

const LegalDocument partnerTerms = LegalDocument(
  title: 'Terms & Conditions',
  subtitle:
      'Restaurant Partner Terms & Conditions · Version ${LegalDetails.version} · '
      'Effective ${LegalDetails.effectiveDate}',
  sections: [
    LegalSection(
      '1. Parties and acceptance',
      'These Restaurant Partner Terms ("Terms") govern participation by the restaurant, cloud '
          'kitchen, food business or other approved seller ("Restaurant Partner") on the Garuda food '
          'ordering marketplace ("Garuda" or "Platform"). The contracting platform entity is '
          '${LegalDetails.legalName}, operating under the brand name Garuda Food Delivery, with its '
          'registered address at ${LegalDetails.registeredAddress}. By signing the partner '
          'agreement, completing onboarding, or continuing to accept orders through Garuda after being '
          'given these Terms, the Restaurant Partner agrees to them.',
    ),
    LegalSection(
      '2. Marketplace role',
      'Garuda provides a technology marketplace through which customers may discover restaurants, '
          'place orders and arrange delivery. Unless a separate written agreement says otherwise, the '
          'Restaurant Partner is the seller and is responsible for preparing, packing and supplying the '
          'food. Garuda may facilitate payment collection, order communication, customer support and '
          'delivery coordination. The exact role of Garuda in each transaction must be reflected '
          'accurately in invoices, customer disclosures and applicable registrations.',
    ),
    LegalSection(
      '3. Onboarding and restaurant information',
      'The Restaurant Partner must provide accurate legal name, business address, contact details, '
          'bank account information, PAN, GSTIN where applicable, FSSAI licence/registration details, '
          'menu, prices, taxes, operating hours and authorised contact persons. The Partner must '
          'promptly update expired, suspended or changed documents and information. Garuda may verify '
          'submitted information and may decline or pause onboarding where required documents are '
          'missing or inconsistent.',
    ),
    LegalSection(
      '4. Licences, food safety and compliance',
      'The Restaurant Partner must maintain all licences and registrations required for its food '
          'business, including applicable FSSAI registration/licence, and comply with food safety, '
          'hygiene, packaging, labelling, weights and measures, consumer protection, tax, labour and '
          'local authority requirements. The Partner is responsible for the quality, safety, '
          'ingredients, allergens, vegetarian/non-vegetarian classification, preparation, storage and '
          'lawful sale of its products. Garuda may request evidence of compliance and suspend listings '
          'where there is a credible safety or legal concern.',
    ),
    LegalSection(
      '5. Menu, prices and availability',
      'The Partner must keep menu descriptions, portion sizes, prices, add-ons, availability and '
          'preparation times accurate. Prices shown on Garuda must not be misleading and must reflect '
          'the Partner\'s approved pricing. The Partner must obtain Garuda\'s approval before using '
          'discounts funded or advertised by Garuda. Garuda may correct obvious listing errors after '
          'notifying the Partner, where practicable.',
    ),
    LegalSection(
      '6. Orders and preparation',
      'The Partner must monitor incoming orders, accept or reject them promptly, and prepare accepted '
          'orders within the displayed preparation time. Repeated unjustified rejections, late '
          'preparation, missing items or order manipulation may result in reduced visibility, '
          'temporary pause or termination. The Partner must not ask customers to cancel through false '
          'reasons or divert Garuda customers off-platform to avoid agreed charges.',
    ),
    LegalSection(
      '7. Packaging and handover',
      'Food must be packed in clean, food-grade, tamper-evident packaging suitable for the item and '
          'journey. The Partner must label orders correctly and hand over the complete order to the '
          'assigned delivery partner after verifying the order reference. The Partner remains '
          'responsible for food preparation and packaging defects occurring before handover. Any '
          'special handling instructions must be communicated through the Platform.',
    ),
    LegalSection(
      '8. Commission and commercial charges',
      'The Restaurant Partner agrees to pay Garuda a platform commission of 20% to 35% on eligible '
          'food-order value, as mutually agreed and recorded in the Partner\'s onboarding form, signed '
          'commercial schedule or other written confirmation. The applicable percentage may differ by '
          'restaurant, outlet, category, promotional arrangement or negotiated package. Garuda must '
          'communicate the applicable rate to the Partner before it takes effect; no rate within the '
          'range applies automatically unless selected and accepted in writing.\n\n'
          'Unless the signed commercial schedule states otherwise, the commission calculation base is '
          'the value of food items after restaurant-funded discounts and before customer delivery '
          'fees, platform delivery fees, tips and separately stated taxes. The parties must expressly '
          'specify treatment of platform-funded discounts, restaurant-funded discounts, add-ons, '
          'packaging charges, cancellations, refunds, GST and other taxes in the commercial schedule. '
          'Any GST or other tax on Garuda\'s commission/service fee will be charged and invoiced as '
          'required by law, in addition to the commission where applicable.\n\n'
          'Illustrative commission schedule (not a default rate), on ₹1,000 eligible food value:\n'
          '• 20%: ₹200, only if agreed in writing\n'
          '• 25%: ₹250, only if agreed in writing\n'
          '• 30%: ₹300, only if agreed in writing\n'
          '• 35%: ₹350, only if agreed in writing\n\n'
          'The examples above are arithmetic illustrations only. The actual rate for each Partner must '
          'be selected and signed/accepted in the commercial schedule. Garuda must not deduct an '
          'undisclosed or unagreed commission.',
    ),
    LegalSection(
      '9. Settlement, invoices and deductions',
      'Garuda will provide settlement statements showing order references, eligible order values, '
          'commission, applicable taxes, refunds, adjustments and net payable amounts. Settlement '
          'frequency, payout timelines, minimum payout threshold, bank details and any permitted '
          'deductions must be specified in the commercial schedule. The Partner must raise a '
          'settlement dispute within ${LegalDetails.disputeWindow} days of the statement, with '
          'supporting order references. Undisputed amounts may be settled while a disputed item is '
          'reviewed.',
    ),
    LegalSection(
      '10. Discounts, promotions and advertising',
      'Each promotion must identify who funds the discount and how it affects commission. Neither '
          'party is required to fund a promotion without prior agreement. Sponsored placements, '
          'advertisements or campaign fees must be separately disclosed and accepted in writing, '
          'including the amount, duration and placement terms.',
    ),
    LegalSection(
      '11. Cancellations, refunds and customer complaints',
      'The Partner must cooperate with Garuda on complaints, missing items, incorrect orders, food '
          'quality concerns and refund investigations. Responsibility for a refund or adjustment will '
          'be assessed based on the cause, available evidence and applicable law. The commercial '
          'schedule should state how restaurant-caused errors, customer cancellations, delivery '
          'incidents and platform errors are financially allocated. Garuda may issue a customer refund '
          'where reasonably necessary to resolve a complaint or comply with law, and may recover an '
          'amount from the Partner only where supported by the agreed policy and evidence.',
    ),
    LegalSection(
      '12. Customer data and confidentiality',
      'Customer information accessed through Garuda may be used only to fulfil the relevant order '
          'and provide related support. The Partner must not retain, sell, disclose, market to or '
          'contact customers outside the permitted purpose, except where the customer separately '
          'consents or law requires it. Both parties must protect confidential commercial information '
          'and apply reasonable security safeguards.',
    ),
    LegalSection(
      '13. Intellectual property and brand use',
      'Each party retains ownership of its name, logo, content and intellectual property. The '
          'Partner grants Garuda a limited, non-exclusive permission during the partnership to display '
          'the Partner\'s approved name, logo, menu, images and listing content for operating and '
          'promoting the Platform. The Partner confirms it has rights to the materials it supplies. '
          'Neither party may misuse the other\'s marks or imply an endorsement beyond the '
          'partnership.',
    ),
    LegalSection(
      '14. Service availability and platform changes',
      'Garuda may maintain, update or temporarily suspend Platform features for maintenance, '
          'security, legal compliance or operational reasons. Garuda does not guarantee uninterrupted '
          'availability, a minimum number of orders, revenue, ranking or customer traffic. Garuda will '
          'use reasonable efforts to communicate material changes affecting Partners.',
    ),
    LegalSection(
      '15. Suspension and termination',
      'Either party may terminate the partnership by giving ${LegalDetails.noticePeriod} days\' '
          'written notice, subject to completion of pending orders and settlement of undisputed dues. '
          'Garuda may immediately suspend listings or access where there is a suspected food-safety '
          'risk, licence lapse, fraud, serious customer harm, data breach, unlawful conduct or material '
          'breach. Where appropriate, Garuda will provide reasons and a reasonable opportunity to '
          'respond or remedy the breach.',
    ),
    LegalSection(
      '16. Liability and indemnity',
      'Each party is responsible for its own acts, omissions and legal obligations. The Partner is '
          'responsible for claims arising from food preparation, ingredients, allergens, product '
          'safety, packaging, its staff and its regulatory non-compliance, to the extent caused by the '
          'Partner. Garuda is responsible for its own platform operations and obligations under '
          'applicable law. Any indemnity, limitation of liability or insurance requirements should be '
          'reviewed by counsel and set out in the signed agreement; nothing here excludes liability '
          'that cannot lawfully be excluded.',
    ),
    LegalSection(
      '17. Grievances and notices',
      'Restaurant Partner support: ${LegalDetails.supportContact}. Grievance officer: '
          '${LegalDetails.grievanceOfficer}. Grievance email: ${LegalDetails.grievanceEmail}. '
          'Registered notice address: ${LegalDetails.registeredAddress}. Complaints will be '
          'acknowledged and handled within applicable legal timelines and the Platform\'s published '
          'grievance process.',
    ),
    LegalSection(
      '18. Governing law and disputes',
      'These Terms are governed by the laws of India. Subject to mandatory statutory remedies and '
          'jurisdiction rules, courts at ${LegalDetails.jurisdiction} will have jurisdiction. The '
          'parties may first attempt to resolve disputes through good-faith discussion. Any '
          'arbitration clause must be separately and clearly agreed in writing, including seat, venue, '
          'rules and appointment procedure.',
    ),
    LegalSection(
      '19. Partner declaration and acceptance',
      'The Restaurant Partner confirms that it has read and understood these Terms, provided '
          'accurate onboarding details, holds the required licences, and accepts the commission rate '
          'and commercial terms specifically recorded in its signed/accepted commercial schedule. The '
          'Partner understands that the 20%–35% range is not itself a selected rate.',
    ),
  ],
);

const LegalDocument partnerPrivacy = LegalDocument(
  title: 'Privacy Policy',
  sections: [
    LegalSection(
      'What we collect',
      'Your name, phone number, restaurant details and location, menu, and compliance '
          'documents (FSSAI, PAN, GSTIN).',
    ),
    LegalSection(
      'Why we use it',
      'To verify your restaurant, show it to customers, route orders and riders, pay you '
          'and provide support.',
    ),
    LegalSection(
      'Customer data',
      'You see a customer\'s name, phone and address only to fulfil their order. Do not use '
          'it for anything else.',
    ),
    LegalSection(
      'Your choices',
      'Contact support to update your details or close your account.',
    ),
  ],
);
