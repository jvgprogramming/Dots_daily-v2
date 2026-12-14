import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/medications_provider.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/charts/chart_card.dart';
import '../widgets/charts/day_timeline.dart';
import '../widgets/charts/progress_ring.dart';
import '../widgets/layout/page_header.dart';
import '../widgets/layout/responsive.dart';
import '../widgets/motion.dart';
import '../widgets/ui/buttons.dart';
import '../widgets/ui/editorial.dart';
import '../widgets/ui/surfaces.dart';
import 'alarm_demo_page.dart';

/// TB patients take all of their medicines together, once a day — so instead
/// of a list of alarms this screen simply lets the patient pick the one time
/// they want to be reminded each day. The dose can be taken any time that day
/// (on an empty stomach, before eating); the reminder is just the nudge.
class ReminderPage extends StatefulWidget {
  final ValueChanged<String>? onViewChange;

  const ReminderPage({super.key, this.onViewChange});

  @override
  State<ReminderPage> createState() => _ReminderPageState();
}

class _ReminderPageState extends State<ReminderPage> {
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  bool _enabled = true;
  bool _saving = false;

  /// Bumped after a clean save so the button flashes its checkmark.
  int _savedTick = 0;
  Timer? _clock;

  /// Lock-screen (full-screen intent) alarm access: null = not checked yet,
  /// true = allowed, false = denied. Session-only, refreshed by each request.
  bool? _fsiAllowed;
  bool _fsiAsking = false;

  int get _notificationId => MedicationsProvider.reminderNotificationId;

  @override
  void initState() {
    super.initState();

    final reminder = context.read<MedicationsProvider>().reminder;
    final (hour, minute) = reminder.timeParts;
    _time = TimeOfDay(hour: hour, minute: minute);
    _enabled = reminder.enabled;

    // Re-arm the saved reminder whenever this screen opens so the alarm keeps
    // firing even after the app or the device restarted.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await _applySchedule(_time, _enabled);
      } catch (e) {
        debugPrint('Could not restore the daily reminder: $e');
      }
    });

    // Keeps the "rings in …" line ticking.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final meds = context.watch<MedicationsProvider>();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: PageScroll(
        children: [
          _buildHeader(),
          const SizedBox(height: AppSpace.md + 2),
          FadeSlideIn(index: 2, child: _buildHero()),
          const SizedBox(height: AppSpace.md),
          FadeSlideIn(index: 3, child: _buildTimelineCard()),
          const SizedBox(height: AppSpace.sm),
          FadeSlideIn(index: 4, child: _buildPermissionCard()),
          const SizedBox(height: AppSpace.sm),
          FadeSlideIn(index: 5, child: _buildEnabledCard()),
          const SizedBox(height: AppSpace.lg),
          FadeSlideIn(index: 6, child: _buildSaveButton()),
          const SizedBox(height: 10),
          FadeSlideIn(index: 6, child: _buildDemoButton()),
          const SizedBox(height: AppSpace.lg),
          FadeSlideIn(index: 7, child: _buildMedicinesCard(meds)),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return PageHeader(
      eyebrow: 'DAILY MEDICATION REMINDER',
      light: 'Daily',
      bold: 'Reminder',
      icon: Icons.alarm_on_rounded,
      actions: [
        CircleIconButton(
          icon: Icons.play_arrow_rounded,
          tooltip: 'See how your alarm works',
          onPressed: _openDemo,
        ),
      ],
    );
  }

  /// The reminder time (tap to change) with a countdown ring to the next ring.
  Widget _buildHero() {
    final p = context.palette;
    final remaining = _nextOccurrence().difference(DateTime.now());
    // How far through the 24h wait we are: the ring fills as the alarm nears.
    final elapsed = _enabled
        ? (1 - remaining.inMinutes / (24 * 60)).clamp(0.0, 1.0)
        : 0.0;

    return PrimaryPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: 'Reminder time ${_fmt(_time)}. ${_nextLabel()}. '
                'Tap to choose a different time.',
            excludeSemantics: true,
            child: InkWell(
              onTap: _pickTime,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Eyebrow(
                          'REMIND ME AT',
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: AnimatedSwitcher(
                            duration: Motion.of(context, Motion.medium),
                            transitionBuilder: (child, a) => FadeTransition(
                              opacity: a,
                              child: SlideTransition(
                                position: Tween(
                                  begin: const Offset(0, 0.25),
                                  end: Offset.zero,
                                ).animate(a),
                                child: child,
                              ),
                            ),
                            child: Text(
                              _fmt(_time),
                              key: ValueKey(_fmt(_time)),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 44,
                                height: 1.0,
                                fontWeight: FontWeight.w300,
                                letterSpacing: -1,
                                fontFeatures: AppType.tabular,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(
                              Icons.edit_rounded,
                              size: 14,
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Tap to choose a different time',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  RevealOnView(
                    builder: (context, visible) => ProgressRing(
                      value: elapsed,
                      size: 104,
                      stroke: 10,
                      run: visible,
                      color: Colors.white,
                      colorEnd: p.primaryTint,
                      track: Colors.white.withValues(alpha: 0.18),
                      knob: false,
                      center: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.notifications_active_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(height: 2),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _countdownShort(remaining),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: AppType.tabular,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          PulseOnChange(
            trigger: _nextLabel(),
            child: StatusChip(
              label: _nextLabel(),
              icon: Icons.schedule_rounded,
              color: Colors.white,
              background: Colors.white.withValues(alpha: 0.16),
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            tone: GlassTone.onPrimary,
            radius: AppRadius.lg,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.restaurant_rounded,
                  size: 16,
                  color: Colors.white,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Take your medicine once a day, on an empty stomach — before eating anything.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "3h 20m" / "45m" for the ring center.
  String _countdownShort(Duration d) {
    if (!_enabled) return 'Off';
    final h = d.inHours;
    final m = d.inMinutes % 60;
    return h >= 1 ? '${h}h ${m.toString().padLeft(2, '0')}m' : '${m}m';
  }

  /// Today on a 24h track: the reminder pinned at its time, and a "now" line
  /// that moves with the screen's clock tick.
  Widget _buildTimelineCard() {
    return ChartCard(
      title: 'Your day',
      unit: '24 hours',
      summary: _enabled
          ? 'Reminder at ${_fmt(_time)} · ${_nextLabel()}'
          : 'Reminder is turned off',
      chart: (context, visible) => DayTimeline(
        reminderMinutes: _time.hour * 60 + _time.minute,
        reminderLabel: _fmt(_time),
        now: DateTime.now(),
        run: visible,
      ),
    );
  }

  /// The alarm covering the lock screen needs full-screen-intent access,
  /// which Android 14+ ships OFF. This card makes the state explicit instead
  /// of relying on a one-shot prompt the user can dismiss or never see.
  Widget _buildPermissionCard() {
    final p = context.palette;
    final granted = _fsiAllowed;
    final blocked = granted == false;

    return SurfaceCard(
      radius: AppRadius.card,
      color: blocked ? p.warningBg : null,
      borderColor: blocked ? p.warning.withValues(alpha: 0.45) : null,
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      child: Row(
        children: [
          PulseOnChange(
            trigger: granted,
            child: IconCircle(
              icon: blocked ? Icons.lock_clock : Icons.alarm_on_rounded,
              size: 42,
              color: blocked ? p.warning : p.primaryStrong,
              background: blocked ? p.card : p.primarySoft,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Lock-screen alarm access',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  granted == false
                      ? 'Blocked — the alarm cannot ring over the lock screen.'
                      : granted == true
                          ? 'Allowed — the alarm covers the lock screen.'
                          : 'Let the alarm ring over your lock screen, like a real alarm.',
                  style: TextStyle(fontSize: 12, height: 1.35, color: p.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PillButton(
            expand: false,
            height: 40,
            variant: blocked ? PillVariant.primary : PillVariant.secondary,
            label: granted == false ? 'Allow' : 'Check',
            busy: _fsiAsking,
            onPressed: _ensureLockScreenPermission,
          ),
        ],
      ),
    );
  }

  /// TB treatment depends on taking a dose every day, so the reminder is not
  /// something to switch off — this card explains that rather than offering a
  /// toggle that would let the alarm be silenced in one tap. The dose itself
  /// can still be taken any time that day.
  Widget _buildEnabledCard() {
    final p = context.palette;
    return SurfaceCard(
      radius: AppRadius.card,
      color: p.primarySoft.withValues(alpha: 0.6),
      borderColor: p.primaryTint,
      elevation: Elevation.flat,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconCircle(
            icon: Icons.event_repeat_rounded,
            size: 42,
            background: p.card,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Every day — your daily dose',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Your TB medicines must be taken daily, so this reminder '
                  'always stays on. Take the dose on an empty stomach, '
                  'before eating anything. You can change the time above.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: p.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton() {
    return PillButton(
      label: _saving ? 'Saving…' : 'Save reminder',
      icon: Icons.check_rounded,
      leadingIcon: true,
      busy: _saving,
      successTick: _savedTick,
      onPressed: _save,
    );
  }

  void _openDemo() => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const AlarmDemoPage()));

  Widget _buildDemoButton() {
    return PillButton(
      variant: PillVariant.ghost,
      height: 50,
      leadingIcon: true,
      icon: Icons.play_circle_outline_rounded,
      label: 'See how your alarm works',
      onPressed: _openDemo,
    );
  }

  Widget _buildMedicinesCard(MedicationsProvider meds) {
    final p = context.palette;
    return SurfaceCard(
      radius: AppRadius.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Medicine in this reminder',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Taken once a day, around your reminder time.',
            style: TextStyle(fontSize: 12.5, color: p.textSecondary),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < meds.medications.length; i++)
            FadeSlideIn(
              index: 8 + i,
              offset: 8,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    IconCircle(icon: Icons.medication_rounded, size: 36),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        meds.medications[i].name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------- Behaviour ----------

  String _fmt(TimeOfDay t) {
    final h = t.hour == 0 ? 12 : (t.hour > 12 ? t.hour - 12 : t.hour);
    return '${h.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} '
        '${t.hour >= 12 ? 'PM' : 'AM'}';
  }

  /// Whether today's dose is already recorded — then nothing rings today.
  /// (`listen: false` so it is safe inside build; build already watches.)
  bool get _doneToday =>
      Provider.of<MedicationsProvider>(context, listen: false).hasTakenToday;

  DateTime _nextOccurrence() {
    final now = DateTime.now();
    var next = DateTime(now.year, now.month, now.day, _time.hour, _time.minute);
    if (_doneToday || !next.isAfter(now)) next = next.add(const Duration(days: 1));
    return next;
  }

  String _nextLabel() {
    if (!_enabled) return 'Reminder is turned off';
    if (_doneToday) return 'Dose recorded today · next alarm tomorrow';
    final diff = _nextOccurrence().difference(DateTime.now());
    final hours = diff.inHours;
    final minutes = diff.inMinutes % 60;
    if (hours >= 1) {
      return 'Rings in ${hours}h ${minutes.toString().padLeft(2, '0')}m';
    }
    return 'Rings in $minutes min';
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'Reminder time',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(primary: AppColors.primary),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _time = picked);
  }

  /// Opens the system page that grants lock-screen (full-screen) alarm
  /// access. Silent no-op returning true when already granted; resolves with
  /// the granted state once the user returns from settings.
  Future<bool> _ensureLockScreenPermission() async {
    setState(() => _fsiAsking = true);
    try {
      final granted =
          await NotificationService().requestFullScreenIntentPermission();
      if (mounted) setState(() => _fsiAllowed = granted);
      return granted;
    } catch (e) {
      debugPrint('Lock-screen permission request failed: $e');
      return false;
    } finally {
      if (mounted) setState(() => _fsiAsking = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);

    final time24 =
        '${_time.hour.toString().padLeft(2, '0')}:'
        '${_time.minute.toString().padLeft(2, '0')}';
    context.read<MedicationsProvider>().updateReminder(
      time: time24,
      enabled: _enabled,
    );

    // Lock-screen access is asked for FIRST, outside the scheduling try:
    // the system page must appear even if scheduling below fails, and the
    // request is a silent no-op once the user has already allowed it.
    final fsiGranted = _enabled ? await _ensureLockScreenPermission() : true;

    try {
      await _applySchedule(_time, _enabled);
      if (!mounted) return;
      if (!_enabled) {
        _showSnack('Daily reminder turned off');
      } else if (fsiGranted) {
        setState(() => _savedTick++);
        _showSnack(
          _doneToday
              ? 'Reminder saved for ${_fmt(_time)} — starting tomorrow, since today’s dose is recorded'
              : 'Reminder saved for ${_fmt(_time)} every day',
        );
      } else {
        _showSnack(
          'Reminder saved — but lock-screen alarms are blocked, so it will '
          'show as a regular notification',
          error: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack('Could not schedule the reminder: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// (Re)schedules the single daily reminder notification.
  Future<void> _applySchedule(TimeOfDay time, bool enabled) async {
    final service = NotificationService();
    await service.cancel(_notificationId);
    if (!enabled) return;

    await service.scheduleDailyAlarm(
      id: _notificationId,
      title: '⏰ Time for your daily dose',
      body: 'Take your medicine on an empty stomach, before eating anything.',
      hour: time.hour,
      minute: time.minute,
      payload: 'alarm:${MedicationsProvider.reminderId}',
      // Today's dose is recorded: no alarm today, even at a later time.
      skipToday: _doneToday,
    );
  }

  void _showSnack(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? context.palette.danger : context.palette.success,
      ),
    );
  }
}
