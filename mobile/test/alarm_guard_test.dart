import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:mobile/pages/alarm_ringing_page.dart';
import 'package:mobile/providers/medications_provider.dart';
import 'package:mobile/theme/app_theme.dart';

void main() {
  Future<void> pumpOpener(WidgetTester tester, MedicationsProvider meds, {bool preview = false}) async {
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: meds,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => AlarmRingingPage.open(context, meds.reminder, preview: preview),
                child: const Text('ring'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ring'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  MedicationsProvider takenToday() {
    final meds = MedicationsProvider();
    if (!meds.hasTakenToday) meds.logDoseOn(DateTime.now());
    expect(meds.hasTakenToday, isTrue);
    return meds;
  }

  testWidgets('the alarm does not ring once today’s dose is recorded', (tester) async {
    await pumpOpener(tester, takenToday());

    expect(find.byType(AlarmRingingPage), findsNothing);
    expect(find.textContaining('no more alarms today'), findsOneWidget);
  });

  testWidgets('the preview still opens after the dose is recorded', (tester) async {
    await pumpOpener(tester, takenToday(), preview: true);

    expect(find.byType(AlarmRingingPage), findsOneWidget);
  });
}
