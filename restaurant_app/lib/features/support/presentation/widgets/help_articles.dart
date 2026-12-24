/// One static Help Center page: a title and a few short sections.
class HelpArticle {
  final String title;
  final List<HelpSection> sections;

  const HelpArticle({required this.title, required this.sections});
}

class HelpSection {
  final String heading;
  final String body;

  const HelpSection(this.heading, this.body);
}

/// ponytail: placeholder copy describing how this app works today; to be reviewed (and
/// replaced) by the business before launch. Kept in code because there is no CMS/help API.
class HelpArticles {
  HelpArticles._();

  static const faqs = HelpArticle(
    title: 'FAQs',
    sections: [
      HelpSection(
        'How do I log in?',
        'Use your mobile number and the OTP we send, or the email and password you registered '
            'with. Forgot your password? Tap "Forgot password?" on the Email login.',
      ),
      HelpSection(
        'How do I stop taking orders for a while?',
        'Switch your restaurant offline under Profile > Restaurant Details. Customers cannot order '
            'from you until you go online again. Your business hours are under Operating Hours.',
      ),
      HelpSection(
        'How is my payout calculated?',
        'For every delivered order, payout = sales − commission − GST on commission. Sales is '
            'your item total plus packing, less your own offers; commission is at your '
            'restaurant\'s rate and GST applies to it. Garuda coupons don\'t reduce your '
            'payout, and delivery fees go to the rider. See Earnings and '
            'Wallet & Payouts > Order earnings for the figures per order.',
      ),
      HelpSection(
        'When do I get paid?',
        'Every Monday Garuda adds up what it owes you for the previous week (Monday to '
            'Sunday) into a statement, then transfers it to your UPI ID or bank account. '
            'Wallet & Payouts shows each statement as Unpaid or Paid, with the date and the '
            'transfer reference. If an adjustment leaves you owing Garuda, it reads "You owe '
            'Garuda" and comes off your next earnings.',
      ),
      HelpSection(
        'Why can\'t customers see my restaurant?',
        'A new restaurant is listed once Garuda approves it and its documents. Check GST / '
            'Documents under Profile, and make sure the restaurant is online and open.',
      ),
    ],
  );

  static const manageOrders = HelpArticle(
    title: 'How to Manage Orders',
    sections: [
      HelpSection(
        'New orders',
        'A new order pops up as a New Order Request and is listed in the Orders tab under New. Tap Accept '
            'and choose how long it will take to prepare, or Reject it if you cannot make it.',
      ),
      HelpSection(
        'Order steps',
        'Placed > Accepted > Preparing > Ready for pickup. Tap "Start preparing" when the kitchen '
            'starts, and "Mark ready for pickup" when the food is packed. A Garuda Pilot then picks it '
            'up and delivers it; you will see when it is picked up and delivered.',
      ),
      HelpSection(
        'Rejecting',
        'You can reject an order until you start preparing it. After that, call Support if '
            'something goes wrong.',
      ),
      HelpSection(
        'Order history',
        'The Orders tab lists your orders with filters, and Order Details shows the items '
            'and customer details for each one.',
      ),
    ],
  );

  static const menuGuidelines = HelpArticle(
    title: 'Menu Guidelines',
    sections: [
      HelpSection(
        'Adding dishes',
        'Open Menu and add a dish with its name, price, category and whether it is veg or '
            'non-veg. Prices are what the customer pays for the food, before delivery.',
      ),
      HelpSection(
        'Availability',
        'Use the switch next to a dish to turn it off when it runs out and back on when it is '
            'available again. Unavailable dishes cannot be ordered.',
      ),
      HelpSection(
        'Photos',
        'Tap a dish\'s picture to add or change its photo. Use a clear, well-lit photo of the '
            'actual dish; JPG or PNG works best.',
      ),
      HelpSection(
        'Offers',
        'Create Offers lets you add a discount code for your restaurant: a percentage or a flat '
            'amount, with a minimum order value and an end date. You can switch an offer off at any time.',
      ),
    ],
  );

  static const about = HelpArticle(
    title: 'About Garuda',
    sections: [
      HelpSection(
        'Garuda Food Delivery',
        'Garuda is Karaikal\'s food delivery platform, connecting local restaurants, customers '
            'and Garuda Pilots who deliver the orders.',
      ),
      HelpSection(
        'Garuda Partner',
        'This app is for restaurant partners: take orders, manage your menu and offers, and '
            'follow your earnings.',
      ),
    ],
  );
}
