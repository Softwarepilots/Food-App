import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/datasources/push_device_remote_datasource.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../network/dio_client.dart';
import '../providers/order_sounds.dart';
import '../router/app_router.dart';
import 'push_routes.dart';

/// Android notification channels: the same ids as the server's `notifications/push.py`.
/// A channel's sound can't change once the phone has created it, so a new sound needs a new id.
/// The sounds are `android/app/src/main/res/raw/garuda_*.m4a` (copies of `assets/sounds/`).
abstract final class PushChannels {
  /// The Garuda eagle: new order (Partner), new job (Pilot), order accepted (customer).
  static const alert = AndroidNotificationChannel(
    'garuda_alert',
    'Order alerts',
    description: 'New orders, new jobs and accepted orders',
    importance: Importance.max,
    sound: RawResourceAndroidNotificationSound('garuda_eagle'),
  );

  static const cancel = AndroidNotificationChannel(
    'garuda_cancel',
    'Cancelled orders',
    importance: Importance.max,
    sound: RawResourceAndroidNotificationSound('garuda_cancel'),
  );

  static const general = AndroidNotificationChannel(
    'garuda_general',
    'Updates',
    importance: Importance.high,
  );

  /// Banners while the app is open: the in-app [OrderSounds] plays the sound instead (once per
  /// order, shared with the polling screens), so this channel is silent.
  static const quiet = AndroidNotificationChannel(
    'garuda_quiet',
    'While the app is open',
    importance: Importance.high,
    playSound: false,
  );

  /// Plus this app's own ring channels (`push_routes.dart`).
  static const all = [alert, cancel, general, quiet, ...appPushChannels];
}

/// The in-app sound for a push that arrives while the app is open (types from push.py).
OrderSound? soundForPush(String? type) => switch (type) {
  'order_received' || 'order_available' => OrderSound.newOrder,
  'order_accepted' => OrderSound.accepted,
  'order_cancelled' => OrderSound.cancelled,
  _ => null,
};

/// FCM push: registers this phone after sign-in, shows pushes that arrive while the app is
/// open, and opens the right screen when one is tapped. With the app closed or in the
/// background Android shows the push itself, with the channel's sound. Same file in the
/// customer, Partner and Pilot apps; only `push_routes.dart` differs. Android only for now:
/// iOS needs an APNs key in Firebase first, and web isn't set up.
class PushNotifications {
  PushNotifications(this._ref);

  final Ref _ref;
  final _local = FlutterLocalNotificationsPlugin();
  final List<StreamSubscription<dynamic>> _subs = [];
  AppLifecycleListener? _lifecycle;
  bool _started = false;

  static bool get _supported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      Firebase.apps.isNotEmpty;

  Future<void> _start() async {
    if (_started) return;
    _started = true;
    // Made now, so it is already listening when the app goes to the background and back.
    _ref.read(orderSoundsProvider);
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_garuda'),
      ),
      onDidReceiveNotificationResponse: (r) => _open(_decode(r.payload)),
    );
    final android = _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    for (final channel in PushChannels.all) {
      await android?.createNotificationChannel(channel);
    }
    // Opening the app clears its pushes from the tray, which also stops a push sound that
    // is still playing: from here on the app plays (and stops) the sounds itself.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_clearTray()));
    unawaited(_clearTray());
    final messaging = FirebaseMessaging.instance;
    _subs
      ..add(FirebaseMessaging.onMessage.listen(_onForeground))
      ..add(FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data)))
      ..add(messaging.onTokenRefresh.listen(_register));
    final opened = await messaging
        .getInitialMessage(); // tapped while the app was closed
    if (opened != null) _open(opened.data);
  }

  /// After sign-in and on every app start while signed in (FCM tokens can change).
  Future<void> signedIn() async {
    if (!_supported) return;
    try {
      await _start();
      await FirebaseMessaging.instance
          .requestPermission(); // Android 13+ asks once
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _register(token);
    } catch (_) {
      // Push is a nicety: the apps still poll, and the in-app lists have everything.
    }
  }

  /// The token dies with the sign-in, so the next user of this phone gets only their pushes.
  Future<void> signedOut() async {
    if (!_supported || !_started) return;
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  Future<void> _register(String token) async {
    if (!_ref.read(authProvider).isAuthenticated) return;
    try {
      await _ref
          .read(pushDeviceDataSourceProvider)
          .register(token: token, platform: 'android');
    } catch (_) {}
  }

  Future<void> _onForeground(RemoteMessage message) async {
    final note = message.notification;
    if (note == null) return;
    final sound = soundForPush(message.data['type'] as String?);
    final orderId = message.data['order_id'] as String?;
    if (sound != null && orderId != null) {
      unawaited(
        _ref.read(orderSoundsProvider).play(orderId, sound, live: true),
      );
    }
    try {
      await _local.show(
        id: (message.messageId ?? '${DateTime.now().microsecondsSinceEpoch}')
            .hashCode,
        title: note.title,
        body: note.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            PushChannels.quiet.id,
            PushChannels.quiet.name,
            importance: Importance.high,
            priority: Priority.high,
            playSound: false,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    } catch (_) {}
  }

  Future<void> _clearTray() async {
    try {
      await _local.cancelAll();
    } catch (_) {}
  }

  static Map<String, dynamic> _decode(String? payload) {
    if (payload == null || payload.isEmpty) return const {};
    try {
      return Map<String, dynamic>.from(jsonDecode(payload) as Map);
    } catch (_) {
      return const {};
    }
  }

  void _open(Map<String, dynamic> data) {
    final target = pushRoute(data);
    if (target == null || !_ref.read(authProvider).isAuthenticated) return;
    final router = _ref.read(goRouterProvider);
    target.tab ? router.go(target.path) : router.push(target.path);
  }

  void dispose() {
    _lifecycle?.dispose();
    for (final s in _subs) {
      s.cancel();
    }
  }
}

final pushDeviceDataSourceProvider = Provider<PushDeviceRemoteDataSource>(
  (ref) => PushDeviceRemoteDataSource(ref.watch(dioProvider)),
);

/// Watched by the app widget: follows sign-in and sign-out for the app's whole life.
final pushNotificationsProvider = Provider<PushNotifications>((ref) {
  final push = PushNotifications(ref);
  ref.listen<AuthState>(authProvider, (previous, next) {
    if (next.isAuthenticated && previous?.isAuthenticated != true) {
      unawaited(push.signedIn());
    } else if (!next.isAuthenticated && previous?.isAuthenticated == true) {
      unawaited(push.signedOut());
    }
  }, fireImmediately: true);
  ref.onDispose(push.dispose);
  return push;
});
