import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/error/app_exception.dart';
import 'package:garuda_delivery/features/orders/presentation/providers/my_deliveries_provider.dart';

void main() {
  test('only "not there yet" and GPS errors skip the reload', () {
    const far = ServerException('far', code: 'too_far');
    const mocked = ServerException('fake', code: 'location_mocked');
    const gone = ServerException('gone', code: 'conflict');
    expect(isWhereaboutsError(far), isTrue);
    expect(isWhereaboutsError(mocked), isTrue);
    expect(isWhereaboutsError(gone), isFalse);
    expect(isWhereaboutsError(Exception('x')), isFalse);
  });
}
