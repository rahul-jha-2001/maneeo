import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/features/push/push_messages.dart';

void main() {
  test('orderIdFromPush reads order_placed only', () {
    expect(
      orderIdFromPush({
        'type': 'order_placed',
        'order_id': 'o1',
        'number': '4',
      }),
      'o1',
    );
    expect(orderIdFromPush({'type': 'other', 'order_id': 'o1'}), isNull);
    expect(orderIdFromPush({'type': 'order_placed'}), isNull);
    expect(orderIdFromPush({}), isNull);
  });
}
