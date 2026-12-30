import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/providers/order_sounds.dart';

void main() {
  testWidgets(
    'a poll right after coming back on screen does not replay the push sound',
    (tester) async {
      final sounds = OrderSounds();
      addTearDown(sounds.dispose);

      // Never left the screen: sounds play.
      expect(sounds.isCatchUp(OrderSound.accepted), isFalse);

      // Background, then back on screen (Android froze the app meanwhile).
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }

      expect(sounds.isCatchUp(OrderSound.accepted), isTrue);
      expect(sounds.isCatchUp(OrderSound.cancelled), isTrue);
      // A push arriving now is live news, and a new order keeps ringing.
      expect(sounds.isCatchUp(OrderSound.accepted, live: true), isFalse);
      expect(sounds.isCatchUp(OrderSound.newOrder), isFalse);
      // Later changes are real-time again.
      final later = DateTime.now().add(const Duration(seconds: 30));
      expect(sounds.isCatchUp(OrderSound.accepted, now: later), isFalse);
    },
  );
}
