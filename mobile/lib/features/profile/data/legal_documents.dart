/// The customer legal texts: the "Customer App Legal Policy Package" draft (Dec 2026,
/// version [LegalDetails.version]), sections 1–10. Shown under Account → Terms & policies,
/// linked from the login screen, and accepted before the first OTP is sent.
library;

/// One heading and its text. Paragraphs in [body] are separated by a blank line.
class LegalSection {
  final String heading;
  final String body;

  const LegalSection(this.heading, this.body);
}

class LegalDocument {
  /// URL slug: `/legal/<id>`.
  final String id;
  final String title;
  final List<LegalSection> sections;

  const LegalDocument({
    required this.id,
    required this.title,
    required this.sections,
  });
}

/// The business details the package leaves blank, in one place.
// ponytail: fill these in (and have the policies reviewed by an Indian lawyer, as the
// package says) before publishing to the stores. Until then the pages show the bracketed
// placeholders.
class LegalDetails {
  LegalDetails._();

  static const String version = '1.0';
  static const String effectiveDate = '[Insert launch/effective date]';
  static const String legalName = '[Insert registered legal name]';
  static const String registeredAddress = '[Insert address]';
  static const String supportPhone = '[Insert phone number]';
  static const String supportEmail = '[Insert email]';
  static const String grievanceOfficer = '[Insert full name]';
  static const String grievanceEmail = '[Insert grievance email]';
  static const String grievancePhone = '[Insert number]';
  static const String privacyEmail = '[Insert email]';
}

const LegalDocument customerTerms = LegalDocument(
  id: 'terms',
  title: 'Terms & Conditions',
  sections: [
    LegalSection(
      'Effective date and scope',
      'Effective Date: ${LegalDetails.effectiveDate}. Version ${LegalDetails.version}. These terms '
          'apply to use of the Garuda Food Delivery customer application in India. By accessing or '
          'using the application, customers agree to these Terms & Conditions and the applicable '
          'Privacy Policy.',
    ),
    LegalSection(
      'Nature of Garuda\'s marketplace',
      'Garuda operates an online marketplace that connects customers with independent restaurants '
          'and food establishments ("Restaurant Partners") and facilitates food delivery through '
          'delivery partners. Garuda provides technology for restaurant discovery, menu browsing, '
          'order placement, payment facilitation, order tracking and customer support. Restaurant '
          'Partners remain responsible for food preparation, quality, hygiene, packaging, menu '
          'accuracy and fulfilment. Delivery partners undertake collection and delivery. Nothing in '
          'these terms removes any statutory responsibility or consumer right applicable to Garuda, a '
          'restaurant or a delivery partner.',
    ),
    LegalSection(
      'Customer registration',
      'Customers must provide accurate information, including a valid mobile number and delivery '
          'details. OTP verification may be required. Customers are responsible for keeping their '
          'account credentials secure and notifying Garuda of suspected unauthorised access. '
          'Customers must be legally capable of entering into transactions; minors should use the '
          'service with the involvement of a parent or legal guardian.',
    ),
    LegalSection(
      'Restaurant listings and menus',
      'Restaurant menus, descriptions, prices, photographs and availability may be supplied by '
          'Restaurant Partners or authorised sources. Availability and prices may change. Images are '
          'illustrative and actual presentation may vary. Customers should check ingredients, '
          'allergens and dietary requirements with the restaurant when necessary.',
    ),
    LegalSection(
      'Placing an order',
      'Customers select a restaurant and items, confirm quantities and delivery address, review '
          'the order summary, select an available payment method and explicitly confirm the order. '
          'Orders are subject to restaurant acceptance and item availability. The app should clearly '
          'communicate whether an order is pending, accepted, rejected, preparing, dispatched, '
          'delivered or cancelled.',
    ),
    LegalSection(
      'Pricing and charges',
      'The order total may include food prices, packaging charges, delivery charges, platform or '
          'convenience fees, applicable taxes and other disclosed charges. The complete payable '
          'amount must be displayed before order confirmation. No undisclosed charge should be '
          'added.',
    ),
    LegalSection(
      'Payments',
      'Depending on availability, payment methods may include UPI, cards, net banking and Cash on '
          'Delivery. Online payments are processed through authorised payment service providers. '
          'Garuda may facilitate collection and settlement of amounts to Restaurant Partners. '
          'Customers should not make duplicate payments without checking transaction status. Cash on '
          'Delivery orders must be paid through the authorised collection process.',
    ),
    LegalSection(
      'Order cancellation',
      'Customers may request cancellation through the app. Orders not yet accepted by a restaurant '
          'may generally be cancelled without charge. After acceptance or commencement of '
          'preparation, cancellation may be restricted or subject to a reasonable, clearly disclosed '
          'charge consistent with applicable law. Restaurant-rejected or unfulfillable orders will be '
          'handled under the refund policy.',
    ),
    LegalSection(
      'Refunds',
      'Refunds may be considered for restaurant-rejected orders, failed or duplicate payments, '
          'eligible cancellations, missing or incorrect items, verified damaged or spilled orders and '
          'other legitimate service failures. Refunds are assessed under the Refund Policy and '
          'applicable law.',
    ),
    LegalSection(
      'Delivery',
      'Delivery is available only in supported locations. Delivery times are estimates and may '
          'change due to traffic, weather, preparation time, road restrictions or operational issues. '
          'Customers must provide accurate addresses and reachable contact details and should be '
          'available to receive orders.',
    ),
    LegalSection(
      'Food quality and safety',
      'Restaurant Partners are responsible for preparing safe and hygienic food, maintaining '
          'applicable licences and registrations, providing accurate menu information, suitable '
          'packaging and required food disclosures. Garuda may coordinate complaint investigations '
          'and take appropriate platform action.',
    ),
    LegalSection(
      'Complaints and support',
      'Customers may report wrong, missing, damaged, delayed or unsatisfactory orders through the '
          'app. They should provide the Order ID, issue description and supporting photographs where '
          'available. Garuda will provide a complaint reference and investigate.',
    ),
    LegalSection(
      'Offers and promotions',
      'Promotions are subject to published conditions, including eligibility, minimum order value, '
          'location, payment method and expiry. Coupons are not redeemable for cash unless expressly '
          'stated. Fraudulent misuse may result in withdrawal of promotional benefits, subject to '
          'law.',
    ),
    LegalSection(
      'Customer conduct',
      'Customers must not place fraudulent orders, misuse promotions, harass restaurant staff or '
          'delivery partners, submit deliberately false reviews or complaints, disrupt the platform or '
          'use Garuda for unlawful purposes.',
    ),
    LegalSection(
      'Reviews and ratings',
      'Reviews should reflect genuine customer experiences. Garuda may moderate unlawful, abusive, '
          'fraudulent or otherwise policy-violating content. Genuine negative feedback will not be '
          'removed merely because it is unfavourable.',
    ),
    LegalSection(
      'Account restriction',
      'Garuda may restrict or suspend accounts for fraud, unlawful activity, security threats or '
          'serious misuse, subject to applicable law and fair procedures. Where reasonably possible, '
          'the customer will be informed of the reason and given an opportunity to challenge the '
          'decision.',
    ),
    LegalSection(
      'Privacy and platform availability',
      'Personal information is handled under the Garuda Privacy Policy and applicable law. Garuda '
          'will make reasonable efforts to maintain platform availability, but temporary interruptions '
          'may occur due to maintenance, network failures, technical issues or circumstances beyond '
          'reasonable control.',
    ),
    LegalSection(
      'Changes and governing law',
      'Garuda may update these terms and publish the revised version with an effective date. These '
          'terms are governed by the laws of India. Nothing limits a customer\'s right to approach a '
          'competent consumer commission or other lawful authority.',
    ),
    LegalSection(
      'Contact details',
      'Legal Business Name: ${LegalDetails.legalName}\n'
          'Registered Address: ${LegalDetails.registeredAddress}\n'
          'Customer Care: ${LegalDetails.supportPhone}\n'
          'Support Email: ${LegalDetails.supportEmail}\n'
          'Grievance Officer: ${LegalDetails.grievanceOfficer}\n'
          'Grievance Email: ${LegalDetails.grievanceEmail}',
    ),
  ],
);

const LegalDocument customerPrivacy = LegalDocument(
  id: 'privacy',
  title: 'Privacy Policy',
  sections: [
    LegalSection(
      'Introduction',
      'This policy explains the personal information Garuda collects through its customer '
          'application, why it is used, how it may be shared and the choices available to '
          'customers.',
    ),
    LegalSection(
      'Information collected',
      'Personal information may include name, mobile number, email address and account details. '
          'Location information may include current or approximate location where permission is '
          'granted, delivery address and location information needed for delivery. Order information '
          'may include restaurant, items, order history, order value, transaction status, complaints '
          'and feedback. Device information may include device type, operating system, app version '
          'and diagnostic or crash information.',
    ),
    LegalSection(
      'Payment information',
      'Payments may be handled by authorised payment service providers. Garuda may receive '
          'transaction references, payment status and necessary payment-related information. Garuda '
          'should not request or store customers\' UPI PINs, card PINs or banking passwords.',
    ),
    LegalSection(
      'Purposes of use',
      'Information may be used to create and maintain accounts, process orders, share necessary '
          'information with restaurants and delivery partners, facilitate payments and refunds, '
          'provide support, prevent fraud, improve the application, send service notifications and '
          'comply with legal obligations.',
    ),
    LegalSection(
      'Sharing',
      'Information may be shared with Restaurant Partners to prepare and fulfil orders; delivery '
          'partners to complete deliveries; payment providers to process transactions; hosting, '
          'technology, analytics and communication providers to operate the service; '
          'customer-support providers where applicable; and authorities where legally required. '
          'Partners should be contractually restricted to using information for authorised '
          'purposes.',
    ),
    LegalSection(
      'Location permissions',
      'Location access may be requested to identify nearby restaurants and assist delivery. '
          'Customers can manage device permissions. Manual address entry may be available where '
          'supported.',
    ),
    LegalSection(
      'Marketing',
      'Service messages may include order confirmations and delivery updates. Marketing '
          'communications must follow applicable consent and communication requirements. Customers '
          'should be able to opt out of promotional communications without losing essential service '
          'notifications.',
    ),
    LegalSection(
      'Security and retention',
      'Garuda will implement reasonable technical and organisational safeguards. Information will '
          'be retained only as long as reasonably necessary for service delivery, legal compliance, '
          'dispute resolution, fraud prevention and other legitimate purposes.',
    ),
    LegalSection(
      'Customer rights',
      'Subject to applicable law, customers may request access to personal information, correction '
          'of inaccurate information, deletion where legally permissible, withdrawal of consent where '
          'processing is based on consent and information about grievance procedures.',
    ),
    LegalSection(
      'Children and third parties',
      'Garuda does not knowingly seek independent accounts for children below the legally '
          'applicable age. Third-party payment, mapping, analytics and communication services may be '
          'governed by their own privacy policies.',
    ),
    LegalSection(
      'Updates and contact',
      'This policy may be updated and the revised version published in the app.\n'
          'Privacy Email: ${LegalDetails.privacyEmail}\n'
          'Customer Support: ${LegalDetails.supportPhone}\n'
          'Legal Business Name: ${LegalDetails.legalName}\n'
          'Registered Address: ${LegalDetails.registeredAddress}',
    ),
  ],
);

const LegalDocument customerCancellation = LegalDocument(
  id: 'cancellation',
  title: 'Order Cancellation Policy',
  sections: [
    LegalSection(
      'Customer cancellation',
      'Customers may request cancellation through the app. Before restaurant acceptance, orders '
          'may generally be cancelled without a cancellation charge and eligible prepaid orders will '
          'receive a full refund. After acceptance or when preparation has begun, cancellation may be '
          'restricted or subject to a reasonable, disclosed charge consistent with applicable law. '
          'After dispatch, ordinary cancellation may not be possible, but genuine service failures '
          'will be reviewed.',
    ),
    LegalSection(
      'Restaurant cancellation',
      'A restaurant may cancel because an item is unavailable, the restaurant is temporarily closed '
          'or another genuine issue prevents fulfilment. Garuda will notify the customer and arrange '
          'an eligible refund.',
    ),
    LegalSection(
      'Garuda cancellation',
      'Garuda may cancel where payment verification fails, the restaurant cannot fulfil the order, '
          'delivery is not possible, a technical or security issue affects the transaction or another '
          'lawful operational reason requires cancellation.',
    ),
    LegalSection(
      'Cancellation charges and refunds',
      'Any charge must be reasonable, disclosed before order placement and consistent with '
          'applicable law. Eligible prepaid refunds will be initiated to the original payment method '
          'or another lawful method agreed with the customer.',
    ),
    LegalSection(
      'Support',
      'Customers can contact Garuda through in-app Help & Support. Email: '
          '${LegalDetails.supportEmail}. Phone: ${LegalDetails.supportPhone}.',
    ),
  ],
);

const LegalDocument customerRefund = LegalDocument(
  id: 'refund',
  title: 'Refund Policy',
  sections: [
    LegalSection(
      'Eligibility',
      'Refunds may be requested for restaurant-rejected orders, unavailable items, deducted payment '
          'without a successfully placed order, duplicate payment, wrong or missing items, damaged or '
          'spilled food, order cancellation by Garuda or the restaurant and other verified service '
          'deficiencies.',
    ),
    LegalSection(
      'How to request',
      'Open the app, go to My Orders, select the relevant order, choose Help & Support, select the '
          'complaint category, describe the issue and attach photographs where available.',
    ),
    LegalSection(
      'Verification',
      'Garuda may verify the complaint with the restaurant, delivery partner and payment provider '
          'and may request additional evidence where reasonably necessary.',
    ),
    LegalSection(
      'Refund method and timing',
      'Eligible online refunds will generally be initiated to the original payment method. Actual '
          'credit timelines depend on the payment provider and banking system. Garuda should '
          'communicate the expected timeline when a refund is approved. Cash on Delivery refunds will '
          'be handled through an approved refund method.',
    ),
    LegalSection(
      'Partial refunds and review',
      'Where only part of an order is affected, an appropriate partial refund may be offered based '
          'on the verified issue. Customers may request a review of a refund decision through '
          'Customer Support.',
    ),
    LegalSection(
      'Fair handling',
      'A refund should not be declined solely because a customer has made a genuine complaint. Any '
          'refusal should be based on the facts and applicable policy and law.',
    ),
    LegalSection(
      'Contact',
      'Garuda Food Delivery. Support Email: ${LegalDetails.supportEmail}. Support Phone: '
          '${LegalDetails.supportPhone}.',
    ),
  ],
);

const LegalDocument customerDelivery = LegalDocument(
  id: 'delivery',
  title: 'Delivery Policy',
  sections: [
    LegalSection(
      'Availability and charges',
      'Delivery is available in selected serviceable locations depending on restaurant location, '
          'customer address and delivery-partner availability. Delivery charges are calculated using '
          'the applicable Garuda pricing structure and shown before order confirmation.',
    ),
    LegalSection(
      'Estimated time',
      'The displayed delivery time is an estimate and may be affected by restaurant preparation, '
          'traffic, weather, road restrictions, delivery-partner availability and unexpected '
          'operational difficulties.',
    ),
    LegalSection(
      'Customer responsibilities',
      'Customers must enter the correct address, provide a reachable mobile number, give accurate '
          'location instructions and be reasonably available to receive the order.',
    ),
    LegalSection(
      'Communication and OTP',
      'Customers may receive calls or messages from delivery partners for coordination. Customers '
          'must not share account credentials, UPI PINs or other sensitive information. Any delivery '
          'OTP should be shared only as part of the specific authorised delivery verification process '
          'shown in the app.',
    ),
    LegalSection(
      'Unavailability and address changes',
      'If a customer is unavailable, the delivery partner may attempt contact and Garuda support may '
          'assist. Address changes after restaurant acceptance or dispatch may not always be possible. '
          'Further action will depend on the order status, circumstances and applicable consumer '
          'rights.',
    ),
    LegalSection(
      'Weather and complaints',
      'Severe weather, floods, road closures and emergencies may cause delay or cancellation. '
          'Customers can report non-delivery, delay or damaged packaging through My Orders → Help & '
          'Support.',
    ),
  ],
);

const LegalDocument customerPayment = LegalDocument(
  id: 'payment',
  title: 'Payment Policy',
  sections: [
    LegalSection(
      'Payment methods',
      'Depending on availability, Garuda may accept UPI, supported UPI applications, debit cards, '
          'credit cards, net banking and Cash on Delivery.',
    ),
    LegalSection(
      'Payment confirmation and failures',
      'Order confirmation depends on the applicable order and payment conditions. If money is '
          'deducted but the order is not confirmed, customers should check transaction status and '
          'contact support. Eligible failed or duplicate payments will be investigated and '
          'refunded.',
    ),
    LegalSection(
      'Cash on Delivery',
      'Where available, customers must pay the displayed amount through the authorised collection '
          'process. Delivery partners must not demand undisclosed additional amounts.',
    ),
    LegalSection(
      'Security',
      'Garuda uses authorised payment service providers and reasonable security measures. Customers '
          'must never disclose UPI PINs, card PINs or banking passwords to Garuda staff, restaurants '
          'or delivery partners.',
    ),
    LegalSection(
      'Taxes and disputes',
      'Applicable taxes and charges will be displayed in the order summary or invoice as required '
          'by law. Payment disputes should be submitted with the Order ID and payment transaction '
          'reference.',
    ),
  ],
);

const LegalDocument customerFoodSafety = LegalDocument(
  id: 'food-safety',
  title: 'Food Safety and Quality Policy',
  sections: [
    LegalSection(
      'Restaurant responsibilities',
      'Each Restaurant Partner must maintain the applicable FSSAI registration or licence, prepare '
          'food hygienically, use suitable food-grade packaging, follow food safety laws, provide '
          'accurate descriptions and maintain proper storage and handling.',
    ),
    LegalSection(
      'Food information',
      'Restaurants must provide accurate information about vegetarian or non-vegetarian '
          'classification, ingredients, known allergens and other legally required food '
          'disclosures.',
    ),
    LegalSection(
      'Allergies',
      'Customers should communicate allergies and dietary restrictions through available '
          'instructions and confirm directly with the restaurant where necessary. Garuda cannot '
          'guarantee an allergen-free preparation environment unless expressly confirmed by the '
          'restaurant.',
    ),
    LegalSection(
      'Packaging and complaints',
      'Restaurants are responsible for suitable packaging and sealing before handover. Customers '
          'should promptly report suspected contamination, foreign objects or unsafe food. Garuda may '
          'investigate and escalate concerns to the restaurant and competent food safety '
          'authority.',
    ),
    LegalSection(
      'Verification',
      'Garuda may verify restaurant registration and licence information and may suspend or remove '
          'a listing where serious compliance concerns arise.',
    ),
  ],
);

const LegalDocument customerGrievance = LegalDocument(
  id: 'grievance',
  title: 'Customer Grievance Redressal Policy',
  sections: [
    LegalSection(
      'Complaint categories',
      'Customers may complain about cancellations, refunds, failed payments, missing or incorrect '
          'items, food quality and safety, delivery delays, delivery-partner conduct, restaurant '
          'service, privacy or application issues.',
    ),
    LegalSection(
      'Submission channels',
      'In-App: My Orders → Help & Support\n'
          'Email: ${LegalDetails.grievanceEmail}\n'
          'Phone: ${LegalDetails.supportPhone}',
    ),
    LegalSection(
      'Reference and acknowledgement',
      'Garuda will provide a unique complaint reference or ticket number. Consumer complaints will '
          'be acknowledged within 48 hours of receipt.',
    ),
    LegalSection(
      'Resolution',
      'Garuda will endeavour to resolve complaints promptly and redress them within one month from '
          'receipt, in accordance with applicable law.',
    ),
    LegalSection(
      'Escalation and rights',
      'If dissatisfied, customers may escalate to the Grievance Officer. Customers retain the right '
          'to approach the National Consumer Helpline, a competent Consumer Commission or another '
          'competent authority.',
    ),
    LegalSection(
      'Grievance Officer',
      'Name: ${LegalDetails.grievanceOfficer}\n'
          'Designation: Grievance Officer\n'
          'Email: ${LegalDetails.grievanceEmail}\n'
          'Phone: ${LegalDetails.grievancePhone}\n'
          'Office Address: ${LegalDetails.registeredAddress}',
    ),
  ],
);

const LegalDocument customerOffers = LegalDocument(
  id: 'offers',
  title: 'Offers and Promotional Policy',
  sections: [
    LegalSection(
      'Offers and eligibility',
      'Garuda may provide discounts, coupons, referral rewards and special offers. Eligibility may '
          'depend on customer account, location, restaurant, minimum order value, payment method and '
          'validity period.',
    ),
    LegalSection(
      'Coupon usage and expiry',
      'Coupons must be used according to published conditions. Expired coupons cannot ordinarily be '
          'redeemed. Coupons are not exchangeable for cash unless expressly stated.',
    ),
    LegalSection(
      'Misuse and transparency',
      'Fraudulent accounts, automated coupon abuse or deliberate misuse may result in suspension of '
          'promotional benefits, subject to law. Discount, minimum order value, expiry, exclusions and '
          'other conditions must be displayed before redemption.',
    ),
    LegalSection(
      'Sponsored restaurants',
      'Paid restaurant promotions and sponsored placements must be clearly identified as '
          'advertisements or sponsored listings.',
    ),
    LegalSection(
      'Changes',
      'Promotional campaigns may be modified subject to applicable law and published offer '
          'conditions.',
    ),
  ],
);

const LegalDocument customerRanking = LegalDocument(
  id: 'ranking',
  title: 'Restaurant Ranking and Sponsored Listing Policy',
  sections: [
    LegalSection(
      'Restaurant discovery',
      'Garuda may display restaurants according to customer searches, location, availability and '
          'other relevant factors.',
    ),
    LegalSection(
      'Ranking factors',
      'Restaurant visibility may consider customer location, distance, availability, estimated '
          'preparation and delivery time, ratings and feedback, menu relevance and service '
          'performance.',
    ),
    LegalSection(
      'Sponsored listings',
      'Restaurants may pay for promotional placement. Sponsored restaurants will be clearly '
          'identified as Sponsored or Advertisement.',
    ),
    LegalSection(
      'Ratings and transparency',
      'Ratings and reviews should be based on genuine customer experiences. Garuda will not '
          'deliberately manipulate search results to mislead customers. Relevant restaurant business '
          'details and available licence information may be displayed.',
    ),
    LegalSection(
      'Updates',
      'This policy may be updated as Garuda introduces additional marketplace features.',
    ),
  ],
);

/// Every policy, in the package's order (Account → Terms & policies).
const List<LegalDocument> customerPolicies = [
  customerTerms,
  customerPrivacy,
  customerCancellation,
  customerRefund,
  customerDelivery,
  customerPayment,
  customerFoodSafety,
  customerGrievance,
  customerOffers,
  customerRanking,
];

LegalDocument? customerPolicyById(String id) {
  for (final doc in customerPolicies) {
    if (doc.id == id) return doc;
  }
  return null;
}
