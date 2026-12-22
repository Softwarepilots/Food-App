import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/orders/data/models/order_message_model.dart';
import 'package:foodapp_customer/features/orders/domain/repositories/order_repository.dart';
import 'package:foodapp_customer/features/orders/presentation/providers/order_chat_provider.dart';
import 'package:foodapp_customer/features/orders/presentation/providers/order_repository_provider.dart';

OrderMessageModel _msg(String id, {bool mine = false}) =>
    OrderMessageModel.fromJson({
      'id': id,
      'sender_role': mine ? 'customer' : 'delivery_partner',
      'body': 'm-$id',
      'created_at': '2026-12-22T10:00:00Z',
      'is_mine': mine,
    });

/// Serves the chat (#75) and records polling cursors; send (#76) can be made to fail.
class _FakeRepo implements OrderRepository {
  final List<String?> afters = [];
  List<OrderMessageModel> serve = [];
  bool canSend = true;
  bool failSend = false;

  @override
  Future<OrderChatModel> getChat(String id, {String? after}) async {
    afters.add(after);
    return OrderChatModel(
      orderId: id,
      status: canSend ? 'out_for_delivery' : 'delivered',
      canSend: canSend,
      messages: serve,
    );
  }

  @override
  Future<OrderMessageModel> sendMessage(String id, String body) async {
    if (failSend) {
      throw const ServerException('Chat is closed.', code: 'conflict');
    }
    return OrderMessageModel.fromJson({
      'id': 'sent',
      'sender_role': 'customer',
      'body': body,
      'created_at': '2026-12-22T10:01:00Z',
      'is_mine': true,
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test('merge appends new messages and skips ids already shown', () {
    final merged = OrderChatNotifier.merge(
      [_msg('a'), _msg('b')],
      [_msg('b'), _msg('c')],
    );
    expect(merged.map((m) => m.id), ['a', 'b', 'c']);
  });

  test('model parses the #75 payload', () {
    final chat = OrderChatModel.fromJson({
      'order_id': 'o-1',
      'status': 'out_for_delivery',
      'can_send': true,
      'messages': [
        {
          'id': 'm-1',
          'sender_role': 'delivery_partner',
          'body': 'On my way',
          'created_at': '2026-12-22T10:00:00Z',
          'is_mine': false,
        },
      ],
    });
    expect(chat.canSend, isTrue);
    expect(chat.messages.single.senderRole, 'delivery_partner');
    expect(chat.messages.single.isMine, isFalse);
  });

  test(
    'loads the thread, sends with trimming, and polls after the last id',
    () async {
      final repo = _FakeRepo()..serve = [_msg('a')];
      final container = ProviderContainer(
        overrides: [orderRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      final sub = container.listen(orderChatProvider('o-1'), (_, _) {});
      addTearDown(sub.close);

      await Future<void>.delayed(Duration.zero);
      var state = container.read(orderChatProvider('o-1'));
      expect((state.isLoading, state.canSend), (false, true));
      expect(state.messages.map((m) => m.id), ['a']);
      expect(repo.afters, [null]);

      final notifier = container.read(orderChatProvider('o-1').notifier);
      expect(await notifier.send('   '), isFalse); // blank: nothing sent
      expect(await notifier.send('  Please call me  '), isTrue);
      state = container.read(orderChatProvider('o-1'));
      expect(state.messages.map((m) => m.body), ['m-a', 'Please call me']);

      // The next poll asks only for messages after the newest one shown.
      repo.serve = [];
      await notifier.retry();
      expect(repo.afters.last, 'sent');
    },
  );

  test('a failed send keeps the thread and reports the failure', () async {
    final repo = _FakeRepo()
      ..serve = [_msg('a')]
      ..failSend = true;
    final container = ProviderContainer(
      overrides: [orderRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    final failures = <String?>[];
    final sub = container.listen(
      orderChatProvider('o-1'),
      (_, next) => failures.add(next.failure?.message),
    );
    addTearDown(sub.close);
    await Future<void>.delayed(Duration.zero);

    repo.canSend = false; // the order was delivered meanwhile
    final ok = await container
        .read(orderChatProvider('o-1').notifier)
        .send('Hello');
    expect(ok, isFalse);
    expect(failures, contains('Chat is closed.'));
    await Future<void>.delayed(Duration.zero);
    final state = container.read(orderChatProvider('o-1'));
    expect(state.messages.map((m) => m.id), ['a']);
    expect(state.canSend, isFalse);
  });
}
