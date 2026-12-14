import 'package:flutter_test/flutter_test.dart';

import 'package:mobile/models/medication.dart';
import 'package:mobile/providers/medications_provider.dart';

/// Today, with nothing recorded yet, is "due" — the patient still has the
/// rest of the day — so it never counts as missed. The clinic's monitoring
/// calendar applies the same rule.
void main() {
  MedicationsProvider withNothingToday() {
    final meds = MedicationsProvider();
    final today = DateTime.now();
    for (final log in meds.logsOnDay(today)) {
      meds.deleteDoseLog(log.id);
    }
    expect(meds.logsOnDay(today), isEmpty);
    return meds;
  }

  test('an open today is due, not missed', () {
    final meds = withNothingToday();
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);

    expect(meds.isTodayDue, isTrue);
    final missedWhileDue = meds.missedCountInMonth(month);

    // Taking today's dose closes the day without changing the missed count.
    meds.logDoseOn(now);
    expect(meds.isTodayDue, isFalse);
    expect(meds.missedCountInMonth(month), missedWhileDue);
  });

  test('a missed record for today makes it count as missed', () {
    final meds = withNothingToday();
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final missedWhileDue = meds.missedCountInMonth(month);

    meds.addDoseLog(
      DoseLog(
        id: 'missed-today',
        medicationId: 'med',
        medicationName: 'Med',
        timestamp: now,
        verified: false,
        status: 'missed',
      ),
    );

    expect(meds.isTodayDue, isFalse);
    // Only when today is inside the regimen does it add a missed day.
    final todayInRegimen = !DateTime(now.year, now.month, now.day)
        .isBefore(meds.regimenStart);
    expect(
      meds.missedCountInMonth(month),
      missedWhileDue + (todayInRegimen ? 1 : 0),
    );
  });
}
