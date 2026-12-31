/// Garuda Pilot's rate card and incentive conditions, as the Garuda team set them (Dec 2026
/// design). Display only: the server doesn't track login hours, rejections or weather, and adds
/// no guarantee top-up or incentive to the wallet. Garuda pays those by hand.
// ponytail: fixed in the app. Move to a server setting (and real payouts) once the rules are final.
class IncentiveRateCard {
  IncentiveRateCard._();

  /// Daily Minimum Guarantee (₹ per day) for a Pilot who meets [loginSlot] / [minimumLogin].
  static const int dailyGuarantee = 400;

  /// The most a Pilot can add on top in a day through [orderIncentives].
  static const int maxDailyExtra = 600;

  /// Mandatory login: the slot to be online in, and the hours it asks for.
  static const String loginSlot = '11am - 11pm';
  static const String loginSlotHours = '10h';

  /// Daily Minimum Guarantee needs this much time online.
  static const String minimumLogin = '10 hours 30 minutes';

  /// The other condition: rejecting more orders than this in a day loses the guarantee.
  static const int maxRejectedOrders = 1;

  static const List<WeatherPay> weatherPay = [
    WeatherPay('Rain', 10),
    WeatherPay('Heavy Rain', 15),
  ];

  /// Order Incentive: orders completed in a day → incentive, and the day's target total
  /// earning at that point.
  static const List<OrderIncentive> orderIncentives = [
    OrderIncentive(orders: 1, incentive: 80, target: 180),
    OrderIncentive(orders: 2, incentive: 150, target: 250),
    OrderIncentive(orders: 3, incentive: 180, target: 300),
    OrderIncentive(orders: 4, incentive: 230, target: 350),
    OrderIncentive(orders: 5, incentive: 300, target: 400),
    OrderIncentive(orders: 6, incentive: 330, target: 450),
    OrderIncentive(orders: 7, incentive: 400, target: 550),
    OrderIncentive(orders: 8, incentive: 450, target: 670),
    OrderIncentive(orders: 9, incentive: 500, target: 750),
    OrderIncentive(orders: 10, incentive: 600, target: 850),
  ];

  static const List<String> importantConditions = [
    'Minimum ₹$dailyGuarantee guaranteed per day.',
    'Earn up to ₹$maxDailyExtra extra via incentives.',
    'Incentives are based on completed orders and may vary.',
    'T&C apply.',
  ];

  /// The highest tier reached with [completedOrders] today, or null before the first.
  static OrderIncentive? reached(int completedOrders) {
    OrderIncentive? best;
    for (final tier in orderIncentives) {
      if (completedOrders >= tier.orders) best = tier;
    }
    return best;
  }
}

class WeatherPay {
  final String condition;
  final int perOrder;

  const WeatherPay(this.condition, this.perOrder);
}

class OrderIncentive {
  final int orders;
  final int incentive;
  final int target;

  const OrderIncentive({
    required this.orders,
    required this.incentive,
    required this.target,
  });
}
