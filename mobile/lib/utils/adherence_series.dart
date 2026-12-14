import '../providers/medications_provider.dart';

/// How a single day stands, for charts. Read-only: computed from the same
/// public provider queries the calendar uses, so the charts and the calendar
/// can never disagree.
enum DayStatus {
  /// A dose was taken and nothing holds it back.
  taken,

  /// Taken, but flagged by the nurse or still needing (new) VOT proof.
  held,

  /// A past day in the regimen with no dose.
  missed,

  /// Today, while nothing is recorded yet ("due today").
  pending,

  /// Before the regimen started, or in the future.
  none,
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

DayStatus dayStatus(MedicationsProvider meds, DateTime day) {
  final today = _day(DateTime.now());
  final d = _day(day);
  if (d.isAfter(today) || d.isBefore(_day(meds.regimenStart))) {
    return DayStatus.none;
  }
  final taken = meds.dosesOnDay(d).isNotEmpty;
  if (taken) return meds.isDayHeld(d) ? DayStatus.held : DayStatus.taken;
  // Today is still due while nothing at all is recorded; a `missed` record
  // (or any past day without a dose) is missed.
  return d == today && meds.logsOnDay(d).isEmpty
      ? DayStatus.pending
      : DayStatus.missed;
}

/// The last [n] days, oldest first, ending today.
List<(DateTime, DayStatus)> lastDays(MedicationsProvider meds, int n) {
  final today = _day(DateTime.now());
  return [
    for (var i = n - 1; i >= 0; i--)
      (
        DateTime(today.year, today.month, today.day - i),
        dayStatus(meds, DateTime(today.year, today.month, today.day - i)),
      ),
  ];
}

/// Share of expected days taken in each of the last [weeks] 7-day windows
/// (oldest first), 0–100. Windows with no expected day are skipped, so a new
/// patient's line starts at their first week.
List<({DateTime weekStart, double percent})> weeklyAdherence(
  MedicationsProvider meds, {
  int weeks = 8,
}) {
  final today = _day(DateTime.now());
  final out = <({DateTime weekStart, double percent})>[];
  for (var w = weeks - 1; w >= 0; w--) {
    var expected = 0;
    var taken = 0;
    for (var i = 0; i < 7; i++) {
      final s = dayStatus(
        meds,
        DateTime(today.year, today.month, today.day - (w * 7 + i)),
      );
      if (s == DayStatus.none || s == DayStatus.pending) continue;
      expected++;
      if (s == DayStatus.taken || s == DayStatus.held) taken++;
    }
    if (expected > 0) {
      out.add((
        weekStart: DateTime(today.year, today.month, today.day - (w * 7 + 6)),
        percent: taken / expected * 100,
      ));
    }
  }
  return out;
}

const monthsShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// `Nov 3`
String shortDate(DateTime d) => '${monthsShort[d.month - 1]} ${d.day}';

/// Taken / held / missed counts for every day of [month].
({int taken, int held, int missed}) monthBreakdown(
  MedicationsProvider meds,
  DateTime month,
) {
  var taken = 0, held = 0, missed = 0;
  final days = DateTime(month.year, month.month + 1, 0).day;
  for (var d = 1; d <= days; d++) {
    switch (dayStatus(meds, DateTime(month.year, month.month, d))) {
      case DayStatus.taken:
        taken++;
      case DayStatus.held:
        held++;
      case DayStatus.missed:
        missed++;
      case DayStatus.pending:
      case DayStatus.none:
        break;
    }
  }
  return (taken: taken, held: held, missed: missed);
}

const weekdayInitials = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
