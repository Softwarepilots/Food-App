import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/cart_item_model.dart';
import '../providers/cart_provider.dart';

/// Adds [item] to the cart, handling the "cart has items from a different
/// restaurant" conflict with a confirm dialog — shared by the food details
/// screen's full "Add to cart" and the menu grid's quick "+" control so the
/// two entry points behave identically. Returns whether the item ended up
/// in the cart (false if the user cancelled the conflict dialog).
Future<bool> addItemToCart(BuildContext context, WidgetRef ref, CartItemModel item) async {
  try {
    ref.read(cartProvider.notifier).addItem(item);
    return true;
  } on DifferentRestaurantException catch (e) {
    if (!context.mounted) return false;
    final shouldReplace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Start a new cart?'),
        content: Text(
          'Your cart has items from ${e.existingRestaurantName}. Adding this item will clear your current cart.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Start new cart')),
        ],
      ),
    );
    if (shouldReplace == true) {
      ref.read(cartProvider.notifier).clear();
      ref.read(cartProvider.notifier).addItem(item);
      return true;
    }
    return false;
  }
}
