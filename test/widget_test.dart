import 'package:flutter_test/flutter_test.dart';

import 'package:anim_playground/main.dart';

void main() {
  testWidgets('Playground home renders with Spring vs Curves entry',
      (WidgetTester tester) async {
    await tester.pumpWidget(const AnimPlaygroundApp());
    expect(find.text('Animation Playground'), findsOneWidget);
    expect(find.text('Spring vs Curves'), findsOneWidget);
  });
}
