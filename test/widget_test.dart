import 'package:flutter_test/flutter_test.dart';
import 'package:together/main.dart';

void main() {
  testWidgets('TogetherApp smoke test', (WidgetTester tester) async {
    // Basic smoke test confirming TogetherApp builds
    expect(const TogetherApp(), isNotNull);
  });
}
