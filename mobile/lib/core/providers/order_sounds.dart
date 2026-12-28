import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The order sounds, files in `assets/sounds/` (audio supplied by the Garuda team).
enum OrderSound {
  /// Plays once.
  accepted('order_accepted.m4a'),

  /// Rings for up to 30 s when the other side cancels (the Garuda team's ask); a cancel
  /// the user made themselves plays once (`ring: false`).
  cancelled('order_cancelled.m4a', ringFor: Duration(seconds: 30)),

  /// A new order (Partner) or a new job (Pilot): the same Garuda eagle as [accepted],
  /// ringing for up to 60 s or until the request is answered ([OrderSounds.stop]).
  /// Its own value, so it doesn't use up that order's once-only [accepted] sound.
  newOrder('order_accepted.m4a', ringFor: Duration(seconds: 60));

  const OrderSound(this.file, {this.ringFor});
  final String file;

  /// How long the sound loops; null = plays once.
  final Duration? ringFor;
}

/// Plays an order sound with a buzz. Same file in the customer, Partner and Pilot apps.
/// Each order plays each sound at most once per app session, so a status seen by two
/// screens (a list poll and the detail poll) doesn't play twice. A new sound replaces
/// the one playing. Sound only plays while the app is on screen: in the background or
/// closed, the push plays it (core/push/push_notifications.dart).
class OrderSounds {
  AudioPlayer? _player;
  Timer? _ringTimer;
  String? _ringingOrderId;
  final Set<String> _played = {};

  /// [orderId] + [sound] is played once; later calls for the same pair are ignored.
  /// [ring] false plays a ringing sound just once (the user's own cancel).
  Future<void> play(String orderId, OrderSound sound, {bool ring = true}) async {
    if (!_played.add('$orderId:${sound.name}')) return;
    // In the background the push (core/push/) already plays this sound: playing it here
    // too would sound twice. Still marked played, so opening the app doesn't replay it.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    await HapticFeedback.mediumImpact();
    final ringFor = ring ? sound.ringFor : null;
    _ringTimer?.cancel();
    _ringingOrderId = ringFor == null ? null : orderId;
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.setReleaseMode(ringFor == null ? ReleaseMode.stop : ReleaseMode.loop);
      await player.play(AssetSource('sounds/${sound.file}'));
      if (ringFor != null) _ringTimer = Timer(ringFor, stop);
    } catch (_) {
      // The sound is a nicety: a device that can't play it (or a test) carries on silently.
    }
  }

  /// Stops a ringing sound early, e.g. once its New Order Request is answered. With
  /// [orderId], only when that order is the one ringing.
  Future<void> stop([String? orderId]) async {
    if (orderId != null && orderId != _ringingOrderId) return;
    _ringTimer?.cancel();
    _ringingOrderId = null;
    try {
      await _player?.stop();
    } catch (_) {}
  }

  void dispose() {
    _ringTimer?.cancel();
    _player?.dispose();
  }
}

final orderSoundsProvider = Provider<OrderSounds>((ref) {
  final sounds = OrderSounds();
  ref.onDispose(sounds.dispose);
  return sounds;
});
