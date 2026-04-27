import 'package:flutter_test/flutter_test.dart';
import 'package:care_plan_app/main.dart';

void main() {
  testWidgets('App boots', (tester) async {
    await tester.pumpWidget(const CarePlanApp());
    expect(find.text('Care Plan Automation'), findsWidgets);
  });
}
