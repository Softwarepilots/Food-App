import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The two order sounds in `assets/sounds/` (audio supplied by the Garuda team).
enum OrderSound { accepted, cancelled }

/// Plays the order accepted / cancelled sound with a buzz. Same file in the customer,
/// Partner and Pilot apps. Each order plays each sound at most once per app session, so
/// a status seen by two screens (a list poll and the detail poll) doesn't play twice.
/// Sound only plays while the app is open: with the app closed it needs push (not wired).
class OrderSounds {
  AudioPlayer? _player;
  final Set<String> _played = {};

  /// [orderId] + [sound] is played once; later calls for the same pair are ignored.
  Future<void> play(String orderId, OrderSound sound) async {
    if (!_played.add('$orderId:${sound.name}')) return;
    await HapticFeedback.mediumImpact();
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.play(AssetSource('sounds/order_${sound.name}.m4a'));
    } catch (_) {
      // The sound is a nicety: a device that can't play it (or a test) carries on silently.
    }
  }

  void dispose() => _player?.dispose();
}

final orderSoundsProvider = Provider<OrderSounds>((ref) {
  final sounds = OrderSounds();
  ref.onDispose(sounds.dispose);
  return sounds;
});
