import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/tracking_model.dart';
import 'available_orders_provider.dart';

/// #71 for the D10 map: the restaurant and drop-off pins don't move, so one fetch per visit
/// is enough. The rider's own pin comes live from [locationSharingProvider], not from here.
final deliveryTrackingProvider = FutureProvider.autoDispose.family<OrderTrackingModel, String>(
  (ref, orderId) => ref.read(deliveryOrderRemoteDataSourceProvider).getTracking(orderId),
);
