import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/error/app_exception.dart';
import 'package:garuda_delivery/features/orders/data/datasources/delivery_order_remote_datasource.dart';
import 'package:garuda_delivery/features/orders/data/models/order_message_model.dart';
import 'package:garuda_delivery/features/orders/presentation/providers/order_chat_provider.dart';

/// Answers every request with one canned response and records what was sent.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Map<String, dynamic> body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

DeliveryOrderRemoteDataSource _datasource(_FakeAdapter adapter) =>
    DeliveryOrderRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

Map<String, dynamic> _message(String id, {bool mine = true}) => {
  'id': id,
  'sender_role': mine ? 'delivery_partner' : 'customer',
  'body': 'On my way',
  'created_at': '2026-12-22T10:00:00Z',
  'is_mine': mine,
};

void main() {
  test('#75 reads the thread and passes the polling cursor', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'order_id': 'o-1',
        'status': 'out_for_delivery',
        'can_send': true,
        'messages': [_message('m-1', mine: false)],
      },
    });
    final chat = await _datasource(adapter).getChat('o-1', after: 'm-0');

    expect(adapter.requests.single.path, '/orders/o-1/messages/');
    expect(adapter.requests.single.queryParameters, {'after': 'm-0'});
    expect(chat.canSend, isTrue);
    expect(chat.messages.single.senderRole, 'customer');
    expect(chat.messages.single.isMine, isFalse);

    await _datasource(adapter).getChat('o-1');
    expect(adapter.requests.last.queryParameters, isEmpty);
  });

  test('#76 sends the body and returns the saved message', () async {
    final adapter = _FakeAdapter(201, {
      'success': true,
      'data': _message('m-2'),
    });
    final sent = await _datasource(adapter).sendMessage('o-1', 'On my way');

    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.data, {'body': 'On my way'});
    expect((sent.id, sent.isMine), ('m-2', true));
  });

  test('#76 after delivery surfaces the 409 as a ServerException', () async {
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {
        'code': 'conflict',
        'message': 'This order is finished, so the chat is closed.',
      },
    });
    expect(
      () => _datasource(adapter).sendMessage('o-1', 'Hi'),
      throwsA(
        isA<ServerException>().having(
          (e) => e.message,
          'message',
          'This order is finished, so the chat is closed.',
        ),
      ),
    );
  });

  test('merge skips messages already shown', () {
    final a = OrderMessageModel.fromJson(_message('a'));
    final b = OrderMessageModel.fromJson(_message('b'));
    expect(OrderChatNotifier.merge([a], [a, b]).map((m) => m.id), ['a', 'b']);
  });
}
