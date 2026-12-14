import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/medication.dart';
import '../models/vot.dart';
import '../providers/medications_provider.dart';
import '../theme/app_theme.dart';
import '../utils/adherence_series.dart';
import '../widgets/charts/donut_chart.dart';
import '../widgets/layout/page_header.dart';
import '../widgets/layout/responsive.dart';
import '../widgets/motion.dart';
import '../widgets/ui/buttons.dart';
import '../widgets/ui/surfaces.dart';
import 'vot/vot_instructions_page.dart';

const List<String> _monthsShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Which days the breakdown filter highlights in the grid.
enum _DayFilter { taken, attention, missed }

/// Month view of every day the patient logged their medicine, so adherence is
/// obvious at a glance and any day can be opened for the details.
class CalendarPage extends StatefulWidget {
  final ValueChanged<String>? onViewChange;

  const CalendarPage({super.key, this.onViewChange});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  /// First day of the visible month.
  late DateTime _month;

  /// Direction of the last month change, so the grid slides from that side.
  int _monthDirection = 0;

  /// Set by tapping a donut segment or a breakdown row: dims every other day.
  _DayFilter? _filter;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  bool get _canGoForward {
    final now = DateTime.now();
    return _month.isBefore(DateTime(now.year, now.month));
  }

  void _changeMonth(int delta) {
    if (delta > 0 && !_canGoForward) return;
    setState(() {
      _monthDirection = delta;
      _month = DateTime(_month.year, _month.month + delta);
    });
  }

  void _toggleFilter(_DayFilter f) =>
      setState(() => _filter = _filter == f ? null : f);

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final meds = context.watch<MedicationsProvider>();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: PageScroll(
        children: [
          const PageHeader(
            eyebrow: 'TREATMENT CALENDAR',
            light: 'Your',
            bold: 'Calendar',
            icon: Icons.calendar_month_rounded,
          ),
          const SizedBox(height: AppSpace.md + 2),
          if (meds.syncError != null || meds.unsyncedCount > 0) ...[
            FadeSlideIn(index: 1, child: _buildSyncNotice(meds)),
            const SizedBox(height: AppSpace.md),
          ],
          FadeSlideIn(index: 2, child: _buildSummary(meds)),
          const SizedBox(height: AppSpace.md),
          FadeSlideIn(index: 3, child: _buildMonthGrid(meds)),
          const SizedBox(height: AppSpace.md),
          FadeSlideIn(index: 4, child: _buildLegend()),
        ],
      ),
    );
  }

  /// Reports an unreachable backend or doses still waiting to sync.
  ///
  /// The app keeps working on local data when the server is away, so without
  /// this the calendar would quietly show doses the web app never received.
  Widget _buildSyncNotice(MedicationsProvider meds) {
    final p = context.palette;
    final pending = meds.unsyncedCount;
    final message =
        meds.syncError ??
        'Syncing $pending ${pending == 1 ? 'dose' : 'doses'}…';

    return SurfaceCard(
      radius: AppRadius.xl,
      color: p.warningBg,
      borderColor: p.warning.withValues(alpha: 0.45),
      elevation: Elevation.flat,
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: p.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: p.textPrimary,
              ),
            ),
          ),
          if (pending > 0)
            TextButton(
              onPressed: meds.isSyncing ? null : () => meds.refresh(),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }

  /// Month navigation plus the month's breakdown: a donut (taken / needs
  /// attention / missed) and the same numbers as tappable rows. Tapping a
  /// segment or row highlights those days in the grid below.
  Widget _buildSummary(MedicationsProvider meds) {
    final p = context.palette;
    final logged = meds.takenCountInMonth(_month);
    final missed = meds.missedCountInMonth(_month);
    final held = monthBreakdown(meds, _month).held.clamp(0, logged);
    final clear = logged - held;
    final adherence = meds.adherenceInMonth(_month);

    final segColors = (
      taken: Colors.white,
      // Strong tints of our amber and red, so every segment stands apart on
      // the green panel (the rows beside it carry the labels).
      attention: Color.lerp(p.warning, Colors.white, 0.3)!,
      missed: Color.lerp(p.danger, Colors.white, 0.2)!,
    );

    return PrimaryPanel(
      child: RevealOnView(
        builder: (context, visible) => Column(
          children: [
            Row(
              children: [
                CircleIconButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'Previous month',
                  tone: CircleTone.onPrimary,
                  onPressed: () => _changeMonth(-1),
                ),
                Expanded(
                  child: Column(
                    children: [
                      AnimatedSwitcher(
                        duration: Motion.of(context, Motion.medium),
                        child: Text(
                          _monthLabel,
                          key: ValueKey(_month),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$logged days logged this month',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                CircleIconButton(
                  icon: Icons.chevron_right_rounded,
                  tooltip: 'Next month',
                  tone: CircleTone.onPrimary,
                  onPressed: _canGoForward ? () => _changeMonth(1) : null,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md + 2),
            LayoutBuilder(
              builder: (context, c) => Row(
                children: [
                  Semantics(
                    label:
                        '$clear days taken, $held need attention, '
                        '$missed missed. Adherence ${adherence.round()} percent.',
                    excludeSemantics: true,
                    child: DonutChart(
                      size: (c.maxWidth * 0.38).clamp(100.0, 132.0),
                      stroke: 13,
                      run: visible,
                      track: Colors.white.withValues(alpha: 0.14),
                      selected: _filter?.index,
                      onSelect: (i) => setState(
                        () => _filter = i == null ? null : _DayFilter.values[i],
                      ),
                      segments: [
                        DonutSegment(
                          'Taken',
                          clear.toDouble(),
                          segColors.taken,
                        ),
                        DonutSegment(
                          'Needs attention',
                          held.toDouble(),
                          segColors.attention,
                        ),
                        DonutSegment(
                          'Missed',
                          missed.toDouble(),
                          segColors.missed,
                        ),
                      ],
                      center: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CountUp(
                            value: adherence.round(),
                            run: visible,
                            suffix: '%',
                            style: AppType.metric(Colors.white, size: 24),
                          ),
                          Text(
                            'Adherence',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(width: c.maxWidth < 300 ? 10 : 14),
                  Expanded(
                    child: Column(
                      children: [
                        _BreakdownRow(
                          label: 'Taken',
                          value: clear,
                          swatch: segColors.taken,
                          selected: _filter == _DayFilter.taken,
                          dimmed:
                              _filter != null && _filter != _DayFilter.taken,
                          onTap: () => _toggleFilter(_DayFilter.taken),
                        ),
                        _BreakdownRow(
                          label: 'Needs attention',
                          value: held,
                          swatch: segColors.attention,
                          selected: _filter == _DayFilter.attention,
                          dimmed:
                              _filter != null &&
                              _filter != _DayFilter.attention,
                          onTap: () => _toggleFilter(_DayFilter.attention),
                        ),
                        _BreakdownRow(
                          label: 'Missed',
                          value: missed,
                          swatch: segColors.missed,
                          selected: _filter == _DayFilter.missed,
                          dimmed:
                              _filter != null && _filter != _DayFilter.missed,
                          onTap: () => _toggleFilter(_DayFilter.missed),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthGrid(MedicationsProvider meds) {
    final p = context.palette;
    final firstOfMonth = DateTime(_month.year, _month.month);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leadingBlanks = firstOfMonth.weekday % 7; // Sunday-first

    return SurfaceCard(
      radius: AppRadius.card,
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
      child: Column(
        children: [
          // Active filter, with a way to clear it.
          AnimatedSize(
            duration: Motion.of(context, Motion.medium),
            curve: Motion.emphasized,
            alignment: Alignment.topCenter,
            child: _filter == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Showing ${_filterLabel(_filter!).toLowerCase()} days',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                        ActionChip(
                          avatar: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: p.primaryStrong,
                          ),
                          label: const Text('Show all'),
                          onPressed: () => setState(() => _filter = null),
                        ),
                      ],
                    ),
                  ),
          ),
          Row(
            children: [
              for (final label in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: p.textTertiary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          AnimatedSwitcher(
            duration: Motion.of(context, Motion.medium),
            switchInCurve: Motion.emphasized,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            transitionBuilder: (child, animation) {
              final incoming = child.key == ValueKey(_month);
              final dx = 0.12 * _monthDirection * (incoming ? 1 : -1);
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: Offset(dx, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: GridView.count(
              key: ValueKey(_month),
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              mainAxisSpacing: 5,
              crossAxisSpacing: 5,
              childAspectRatio: 0.92,
              children: [
                for (var i = 0; i < leadingBlanks; i++) const SizedBox.shrink(),
                for (var day = 1; day <= daysInMonth; day++)
                  _buildDayCell(meds, DateTime(_month.year, _month.month, day)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _filterLabel(_DayFilter f) => switch (f) {
    _DayFilter.taken => 'Taken',
    _DayFilter.attention => 'Needs attention',
    _DayFilter.missed => 'Missed',
  };

  Widget _buildDayCell(MedicationsProvider meds, DateTime day) {
    final p = context.palette;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isToday = day == today;
    final isFuture = day.isAfter(today);
    final beforeStart = day.isBefore(meds.regimenStart);

    final logs = meds.logsOnDay(day);
    // A day the backend recorded as `missed` carries a log row but no dose, so it
    // has to render as missed rather than as a logged one.
    final doses = logs.where((log) => !log.isMissed).toList();
    final taken = doses.isNotEmpty;
    // Held out of adherence: a nurse flag, or a VOT dose that still needs
    // (new) proof. Shown amber so the patient knows to act on it.
    final flagged = taken && meds.isDayHeld(day);
    final awaitingReview =
        taken &&
        !flagged &&
        (meds.votStatusOn(day) == 'pending' ||
            meds.votStatusOn(day) == 'uploading');
    // Today with nothing recorded yet is "due", not missed — the patient still
    // has the rest of the day (same rule as the clinic's monitoring calendar).
    final due = isToday && !beforeStart && logs.isEmpty;
    final missed = !taken && !isFuture && !beforeStart && !due;

    Color background = Colors.transparent;
    Color foreground = p.textPrimary;
    Color borderColor = Colors.transparent;
    Widget? marker;
    String status;

    if (due) {
      background = p.primarySoft;
      foreground = p.primaryStrong;
      marker = Icon(Icons.schedule_rounded, size: 10, color: p.primaryStrong);
      status = 'dose due today';
    } else if (taken && !flagged) {
      background = p.primary;
      foreground = Colors.white;
      // Counts already; the hourglass says the nurse has not reviewed it yet.
      marker = Icon(
        awaitingReview ? Icons.hourglass_top_rounded : Icons.check_rounded,
        size: 10,
        color: Colors.white,
      );
      status = awaitingReview ? 'taken, waiting for nurse review' : 'taken';
    } else if (flagged) {
      background = p.warningBg;
      foreground = p.warning;
      borderColor = p.warning.withValues(alpha: 0.6);
      marker = Icon(Icons.flag_rounded, size: 10, color: p.warning);
      status = 'needs attention';
    } else if (missed) {
      background = p.dangerBg;
      foreground = p.textSecondary;
      borderColor = p.danger.withValues(alpha: 0.4);
      status = 'missed';
    } else {
      // Future days and days before the regimen started.
      foreground = p.textMuted.withValues(alpha: 0.6);
      status = 'no dose expected';
    }

    final matchesFilter = switch (_filter) {
      null => true,
      _DayFilter.taken => taken && !flagged,
      _DayFilter.attention => flagged,
      _DayFilter.missed => missed,
    };

    return Semantics(
      label: '${_monthDay(day)}, $status${isToday ? ', today' : ''}',
      button: !(isFuture || beforeStart),
      excludeSemantics: true,
      child: AnimatedOpacity(
        duration: Motion.of(context, Motion.medium),
        opacity: matchesFilter ? 1 : 0.22,
        child: AnimatedScale(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.spring,
          scale: _filter != null && matchesFilter ? 1.06 : 1,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              // Future days and days before the regimen started have no history.
              onTap: (isFuture || beforeStart)
                  ? null
                  : () => _showDaySheet(day, doses),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Container(
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: isToday ? p.primaryStrong : borderColor,
                    width: isToday ? 2 : 1,
                  ),
                ),
                // Scales down rather than overflowing when the system text
                // size is large or the phone is narrow.
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${day.day}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: isToday
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: foreground,
                            ),
                          ),
                          ?marker,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLegend() {
    final p = context.palette;
    return SurfaceCard(
      radius: AppRadius.xxl,
      padding: const EdgeInsets.all(14),
      child: Wrap(
        spacing: 18,
        runSpacing: 10,
        children: [
          _LegendDot(
            color: p.primary,
            label: 'Taken',
            icon: Icons.check_rounded,
          ),
          _LegendDot(
            color: p.warning,
            label: 'Needs attention',
            icon: Icons.flag_rounded,
          ),
          _LegendDot(
            color: p.primary,
            label: 'Due today',
            icon: Icons.schedule_rounded,
          ),
          _LegendDot(color: p.danger, label: 'Missed'),
          _LegendDot(color: p.primaryStrong, label: 'Today', ring: true),
        ],
      ),
    );
  }

  // ---------- Day detail ----------

  /// Whether a patient may log a dose for a past day with nothing recorded.
  /// Off: dosing is strictly video-observed, so a dose can only be recorded on
  /// the day it is taken. Set to true to bring the backfill button back.
  static const bool _allowPastDayLogging = false;

  /// [doses] are only the doses actually taken — a day the backend marked
  /// `missed` correctly arrives here empty, so it offers the backfill action.
  Future<void> _showDaySheet(DateTime day, List<DoseLog> doses) async {
    // Without an assigned regimen the backend would have nothing to record the
    // dose against, so the action is withheld rather than failing on tap.
    final meds = context.read<MedicationsProvider>();
    final p = context.palette;
    final canLog = meds.canLogDoses;
    final now = DateTime.now();
    final isToday =
        day.year == now.year && day.month == now.month && day.day == now.day;
    final showLogButton = _allowPastDayLogging || isToday;
    final isVot = meds.isVotEnrolled;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconCircle(
                      icon: doses.isEmpty
                          ? Icons.event_busy_rounded
                          : Icons.event_available_rounded,
                      size: 44,
                      color: doses.isEmpty ? p.danger : p.primaryStrong,
                      background: doses.isEmpty ? p.dangerBg : p.primarySoft,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _longDate(day),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                              color: p.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            doses.isEmpty
                                ? 'No dose logged for this day'
                                : '${doses.length} dose${doses.length == 1 ? '' : 's'} logged',
                            style: TextStyle(
                              fontSize: 13,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (doses.isEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: p.dangerBg,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(
                        color: p.danger.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      'You did not record taking your medicine on this day.',
                      style: TextStyle(fontSize: 13, color: p.textPrimary),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (!showLogButton)
                    Text(
                      'Doses can only be recorded on the day you take them. '
                      'If you took your medicine on this day, please tell '
                      'your nurse.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: p.textSecondary,
                      ),
                    )
                  else ...[
                    PillButton(
                      height: 52,
                      leadingIcon: true,
                      icon: isVot
                          ? Icons.videocam_rounded
                          : Icons.add_task_rounded,
                      label: isVot ? 'Record this dose' : 'Log this dose',
                      onPressed: canLog
                          ? () => isVot
                                ? _recordProof(sheetContext, forDay: day)
                                : _logMissedDose(sheetContext, day)
                          : null,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      canLog
                          ? (isVot
                                ? 'Use this if you took your medicine but did not '
                                      'record it. Your nurse reviews the recording.'
                                : 'Use this if you took your medicine but forgot to log '
                                      'it. It is saved as logged and counts right away.')
                          : 'No active treatment regimen is assigned to your '
                                'account yet, so a dose cannot be logged.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ] else
                  for (var i = 0; i < doses.length; i++)
                    FadeSlideIn(
                      index: i,
                      offset: 10,
                      child: _buildLogTile(doses[i], sheetContext),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLogTile(DoseLog log, BuildContext sheetContext) {
    final p = context.palette;
    final vot = log.hasQueuedProof ? 'uploading' : log.verificationStatus;
    // On file but not verified. Never re-recordable: the medicine may already
    // have been taken, so the patient talks to their nurse instead.
    final unverified = VotStatusText.isUnverified(vot);
    final held = log.flagged || unverified;

    final Color color;
    final IconData icon;
    final String badge;
    if (log.flagged) {
      color = p.warning;
      icon = Icons.flag_rounded;
      badge = 'Flagged';
    } else if (vot == 'uploading') {
      color = p.textSecondary;
      icon = Icons.cloud_upload_outlined;
      badge = 'Not sent yet';
    } else if (vot != null) {
      color = switch (vot) {
        'verified' => p.success,
        'pending' => p.primaryStrong,
        _ => p.warning,
      };
      icon = switch (vot) {
        'verified' => Icons.verified_rounded,
        'pending' => Icons.hourglass_top_rounded,
        _ => Icons.support_agent_rounded,
      };
      badge = VotStatusText.label(vot);
    } else {
      color = held ? p.warning : p.success;
      icon = Icons.check_circle_rounded;
      badge = 'Logged';
    }

    final note = log.reviewReason ?? (log.flagged ? log.flagReason : null);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.subtle,
        border: Border.all(color: p.borderLight),
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconCircle(
                icon: icon,
                size: 38,
                color: color,
                background: color.withValues(alpha: 0.12),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      log.medicationName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      log.formattedDateTime,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: StatusChip(
                  label: badge,
                  color: color,
                  background: color.withValues(alpha: 0.12),
                  dense: true,
                ),
              ),
            ],
          ),
          if (note != null && note.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Nurse: $note',
              style: TextStyle(fontSize: 12.5, color: p.textPrimary),
            ),
          ],
          if (vot == 'pending') ...[
            const SizedBox(height: 8),
            Text(
              'Counts toward your treatment while your nurse reviews it.',
              style: TextStyle(fontSize: 12, color: p.textSecondary),
            ),
          ],
          if (unverified) ...[
            const SizedBox(height: 8),
            Text(
              'This dose can’t be recorded again. If you took your medicine, '
              'please let your nurse know.',
              style: TextStyle(fontSize: 12, height: 1.4, color: p.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  /// Opens the VOT recording flow for a past or re-requested dose.
  Future<void> _recordProof(
    BuildContext sheetContext, {
    DoseLog? existing,
    DateTime? forDay,
  }) async {
    Navigator.of(sheetContext).pop();
    final sent = await startVotFlow(
      context,
      existing: existing,
      forDay: forDay,
    );
    if (!sent || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Proof sent — your nurse will review it.'),
        backgroundColor: context.palette.success,
      ),
    );
  }

  // ---------- Formatting ----------

  String get _monthLabel {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[_month.month - 1]} ${_month.year}';
  }

  String _longDate(DateTime day) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return '${weekdays[day.weekday - 1]}, ${_monthsShort[day.month - 1]} '
        '${day.day}, ${day.year}';
  }

  String _monthDay(DateTime day) => '${_monthsShort[day.month - 1]} ${day.day}';

  /// Records a dose the patient forgot to log, then refreshes the month view.
  void _logMissedDose(BuildContext sheetContext, DateTime day) {
    final log = context.read<MedicationsProvider>().logDoseOn(day);
    Navigator.of(sheetContext).pop();

    if (log == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Dose logged for ${_monthDay(day)}'),
        backgroundColor: context.palette.success,
      ),
    );
  }
}

// =====================================================================
// Small pieces
// =====================================================================

/// One line of the month breakdown on the green panel; tap to filter.
class _BreakdownRow extends StatelessWidget {
  final String label;
  final int value;
  final Color swatch;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  const _BreakdownRow({
    required this.label,
    required this.value,
    required this.swatch,
    required this.selected,
    required this.dimmed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label:
          '$label: $value days. ${selected ? 'Showing only these days.' : 'Tap to highlight these days.'}',
      excludeSemantics: true,
      child: AnimatedOpacity(
        duration: Motion.fast,
        opacity: dimmed ? 0.55 : 1,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.emphasized,
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: swatch,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ),
                    ),
                    PulseOnChange(
                      trigger: value,
                      child: Text(
                        '$value',
                        style: AppType.metric(Colors.white, size: 17),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final bool ring;
  final IconData? icon;

  const _LegendDot({
    required this.color,
    required this.label,
    this.ring = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: ring ? Colors.transparent : color,
            shape: BoxShape.circle,
            border: ring ? Border.all(color: color, width: 2) : null,
          ),
          child: icon == null
              ? null
              : Icon(icon, size: 10, color: Colors.white),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: context.palette.textSecondary),
        ),
      ],
    );
  }
}
