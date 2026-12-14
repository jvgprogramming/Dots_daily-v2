import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../models/medication.dart';
import '../providers/medications_provider.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import '../utils/adherence_series.dart';
import '../widgets/charts/activity_bars.dart';
import '../widgets/charts/chart_card.dart';
import '../widgets/charts/progress_ring.dart';
import '../widgets/charts/sparkline.dart';
import '../widgets/layout/responsive.dart';
import '../widgets/motion.dart';
import '../widgets/ui/buttons.dart';
import '../widgets/ui/editorial.dart';
import '../widgets/ui/morph.dart';
import '../widgets/ui/surfaces.dart';
import 'alarm_ringing_page.dart';
import 'metric_detail_page.dart';
import 'vot/vot_instructions_page.dart';

/// `February 16, 2026`-style date for the follow-up card.
String _formatFollowUpDate(DateTime date) {
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

// Shared-element tags: a tile and its detail screen.
const _tagCourse = 'metric-course';
const _tagStreak = 'metric-streak';
const _tagAdherence = 'metric-adherence';
const _tagFollowUp = 'metric-followup';

/// Avatar → profile morph.
const profileAvatarTag = 'profile-avatar';

class DashboardPage extends StatefulWidget {
  final ValueChanged<String>? onViewChange;

  const DashboardPage({super.key, this.onViewChange});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  /// First day of the month the home calendar shows.
  late DateTime _month;

  /// Direction of the last month change (-1 back, 1 forward), so the grid
  /// slides in from the matching side.
  int _monthDirection = 0;

  /// Drives the hero's parallax.
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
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

  void _openDetail(Widget page) {
    Navigator.of(context).push(morphRoute(context, (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final meds = context.watch<MedicationsProvider>();
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final p = context.palette;

    final now = DateTime.now();
    final today =
        '${_weekdayName(now.weekday)}, ${_monthName(now.month)} ${now.day}, ${now.year}';
    final todayAlarms = meds.upcomingAlarms.take(3).toList();

    return RefreshIndicator(
      color: p.primary,
      backgroundColor: p.card,
      edgeOffset: MediaQuery.paddingOf(context).top,
      onRefresh: () => meds.refresh(),
      child: PageScroll(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _buildTopBar(p, meds, user?.initials ?? ''),
          const SizedBox(height: AppSpace.md + 2),
          _buildTitle(p, user?.firstName ?? '', today),
          const SizedBox(height: AppSpace.xs),
          _buildHero(context, p, meds),
          const SizedBox(height: AppSpace.md),
          FadeSlideIn(
            index: 3,
            child: _buildSummaryPanel(
              context,
              p,
              meds,
              user?.initials ?? '',
              user?.firstName ?? '',
            ),
          ),
          if (meds.isVotEnrolled) ...[
            const SizedBox(height: AppSpace.md),
            FadeSlideIn(index: 4, child: _buildVotCard(context, p, meds)),
          ],
          const SizedBox(height: AppSpace.md),
          FadeSlideIn(index: 4, child: _buildFollowUpCard(p, meds)),
          const SizedBox(height: AppSpace.md),
          FadeSlideIn(index: 5, child: _buildActivityChart(p, meds)),
          const SizedBox(height: AppSpace.md),
          FadeSlideIn(index: 6, child: _buildTreatmentCalendar(p, meds)),
          if (todayAlarms.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            FadeSlideIn(index: 7, child: _buildTodayDoses(p, todayAlarms)),
          ],
        ],
      ),
    );
  }

  // ---------- Header ----------

  Widget _buildTopBar(AppPalette p, MedicationsProvider meds, String initials) {
    final needsSync = meds.syncError != null || meds.unsyncedCount > 0;
    return FadeSlideIn(
      offset: 8,
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Profile',
            child: GestureDetector(
              onTap: () => widget.onViewChange?.call('profile'),
              child: AvatarCircle(
                initials: initials,
                size: 48,
                heroTag: profileAvatarTag,
              ),
            ),
          ),
          const Spacer(),
          CircleIconButton(
            icon: Icons.sync_rounded,
            tooltip: needsSync ? 'Sync now — not everything is synced' : 'Sync now',
            badge: needsSync,
            onPressed: meds.isSyncing ? null : () => meds.refresh(),
          ),
          const SizedBox(width: 10),
          CircleIconButton(
            icon: Icons.settings_rounded,
            tooltip: 'Settings',
            onPressed: () => widget.onViewChange?.call('profile'),
          ),
        ],
      ),
    );
  }

  Widget _buildTitle(AppPalette p, String firstName, String today) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FadeSlideIn(
          offset: 8,
          child: Text(
            firstName.isEmpty ? 'Welcome back' : 'Welcome back, $firstName',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: p.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 2),
        const EditorialTitle(
          light: 'Treatment',
          bold: 'Status',
          icon: Icons.monitor_heart_rounded,
        ),
        const SizedBox(height: 6),
        FadeSlideIn(
          delay: const Duration(milliseconds: 260),
          offset: 6,
          child: Eyebrow(today.toUpperCase()),
        ),
      ],
    );
  }

  // ---------- Hero: course ring with floating glass cards ----------

  Widget _buildHero(BuildContext context, AppPalette p, MedicationsProvider meds) {
    final daysLabel = meds.totalScheduledDays != null
        ? '${meds.treatmentDays} of ${meds.totalScheduledDays} days taken'
        : '${meds.treatmentDays} days taken';
    final weekly = weeklyAdherence(meds);

    return RevealOnView(
      builder: (context, visible) => LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final ring = (w * 0.62).clamp(180.0, 250.0);
          final height = ring + 64;
          final cardW = (w * 0.4).clamp(124.0, 168.0);

          // Parallax: layers drift at different speeds as the page scrolls.
          Widget drift(double factor, Widget child) => AnimatedBuilder(
                animation: _scroll,
                child: child,
                builder: (context, child) {
                  final off = _scroll.hasClients
                      ? _scroll.offset.clamp(0.0, 400.0)
                      : 0.0;
                  return Transform.translate(
                    offset: Offset(0, -off * factor),
                    child: child,
                  );
                },
              );

          return Column(
            children: [
              SizedBox(
                height: height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Halo + course ring + sphere.
                    Positioned(
                      left: (w - ring) / 2,
                      top: 24,
                      child: drift(
                        0.04,
                        _CourseOrb(
                          size: ring,
                          percent: meds.progressPercentage,
                          run: visible,
                          onTap: () => _openCourseDetail(daysLabel),
                        ),
                      ),
                    ),
                    // Streak.
                    Positioned(
                      left: 0,
                      top: 4,
                      width: cardW,
                      child: drift(
                        0.16,
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 260),
                          scale: true,
                          child: _HeroGlass(
                            icon: Icons.local_fire_department_rounded,
                            iconColor: p.warning,
                            label: 'Streak',
                            child: _countLine(
                              p,
                              meds.currentStreak,
                              meds.currentStreak == 1 ? 'day' : 'days',
                              visible,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Adherence with its weekly sparkline.
                    Positioned(
                      right: 0,
                      top: height * 0.5,
                      width: cardW,
                      child: drift(
                        0.24,
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 380),
                          scale: true,
                          child: _HeroGlass(
                            icon: Icons.insights_rounded,
                            label: 'Adherence',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _countLine(
                                  p,
                                  meds.adherenceRate.round(),
                                  '%',
                                  visible,
                                ),
                                if (weekly.length >= 2) ...[
                                  const SizedBox(height: 6),
                                  Sparkline(
                                    values: [for (final x in weekly) x.percent],
                                    max: 100,
                                    height: 26,
                                    run: visible,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Days taken.
                    Positioned(
                      left: 0,
                      bottom: 0,
                      width: cardW,
                      child: drift(
                        0.1,
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 500),
                          scale: true,
                          child: _HeroGlass(
                            icon: Icons.task_alt_rounded,
                            label: 'Days taken',
                            child: _countLine(
                              p,
                              meds.treatmentDays,
                              meds.totalScheduledDays != null
                                  ? 'of ${meds.totalScheduledDays}'
                                  : 'days',
                              visible,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Complete your full course for successful recovery.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: p.textTertiary),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _countLine(AppPalette p, num value, String unit, bool run) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          CountUp(value: value, run: run, style: AppType.metric(p.textPrimary, size: 24)),
          const SizedBox(width: 4),
          Text(
            unit,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: p.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Summary panel: user chip, 2×2 metrics, today's dose ----------

  Widget _buildSummaryPanel(
    BuildContext context,
    AppPalette p,
    MedicationsProvider meds,
    String initials,
    String firstName,
  ) {
    final next = meds.nextAlarm;
    final (nextTime, nextUnit) = _splitTime(next?.displayTime);
    final followStatus = meds.nextFollowUpStatus;
    final followDate = meds.nextFollowUpDate;

    return PrimaryPanel(
      child: RevealOnView(
        builder: (context, visible) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: AvatarChip(
                    initials: initials,
                    name: firstName.isEmpty ? 'My plan' : firstName,
                    onTap: () => widget.onViewChange?.call('profile'),
                  ),
                ),
                const SizedBox(width: 12),
                CircleIconButton(
                  icon: Icons.calendar_month_rounded,
                  tooltip: 'Open calendar',
                  tone: CircleTone.onPrimary,
                  onPressed: () => widget.onViewChange?.call('calendar'),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Row(
              children: [
                Expanded(
                  child: MetricTile(
                    icon: Icons.alarm_rounded,
                    label: 'Next dose',
                    tag: next != null ? 'Play' : 'Set up',
                    value: nextTime,
                    unit: nextUnit,
                    // Plays the alarm screen as a preview, as before.
                    onTap: next != null
                        ? () => AlarmRingingPage.open(context, next)
                        : () => widget.onViewChange?.call('reminder'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricTile(
                    icon: Icons.local_fire_department_rounded,
                    label: 'Streak',
                    count: meds.currentStreak,
                    unit: meds.currentStreak == 1 ? 'day' : 'days',
                    run: visible,
                    heroTag: _tagStreak,
                    onTap: _openStreakDetail,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: MetricTile(
                    icon: Icons.insights_rounded,
                    label: 'Adherence',
                    count: meds.adherenceRate.round(),
                    unit: '%',
                    run: visible,
                    heroTag: _tagAdherence,
                    onTap: _openAdherenceDetail,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricTile(
                    icon: Icons.event_rounded,
                    label: 'Follow-up',
                    tag: switch (followStatus) {
                      'overdue' => 'Overdue',
                      'due' => 'Soon',
                      _ => 'Next',
                    },
                    value: followDate != null ? shortDate(followDate) : 'None',
                    unit: followDate != null ? '${followDate.year}' : '',
                    heroTag: _tagFollowUp,
                    onTap: _openFollowUpDetail,
                  ),
                ),
              ],
            ),
            if (meds.canLogDoses) ...[
              const SizedBox(height: AppSpace.md),
              AnimatedSwitcher(
                duration: Motion.of(context, Motion.morph),
                switchInCurve: Motion.emphasized,
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SizeTransition(sizeFactor: a, child: child),
                ),
                child: meds.hasTakenToday
                    ? KeyedSubtree(
                        key: const ValueKey('done'),
                        child: _todayDoneCard(p, meds),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('todo'),
                        child: _todayActionCard(context, p, meds),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// "09:00 AM" → ("09:00", "AM").
  (String, String) _splitTime(String? display) {
    if (display == null) return ('Not set', '');
    final i = display.lastIndexOf(' ');
    if (i <= 0) return (display, '');
    return (display.substring(0, i), display.substring(i + 1));
  }

  // ---------- Today's dose (the main action) ----------

  /// Not taken yet: a big primary action. VOT patients record proof; everyone
  /// else confirms with one tap. The dose can be taken any time during the
  /// day, so this lives on the home screen, not only on the alarm.
  Widget _todayActionCard(
    BuildContext context,
    AppPalette p,
    MedicationsProvider meds,
  ) {
    final isVot = meds.isVotEnrolled;

    Future<void> onPressed() async {
      if (isVot) {
        final sent = await startVotFlow(context);
        if (sent && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Dose recorded — your nurse will review it.')),
          );
        }
      } else {
        meds.logDoseOn(DateTime.now(), notes: 'Logged from home');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Nice! Today\'s dose is logged.')),
          );
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(height: 1, color: Colors.white.withValues(alpha: 0.18)),
        const SizedBox(height: AppSpace.md),
        Eyebrow("TODAY'S DOSE", color: Colors.white.withValues(alpha: 0.8)),
        const SizedBox(height: 6),
        const Text(
          'You haven\'t taken it yet',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: Colors.white,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          isVot
              ? 'Record yourself taking your medicine on an empty stomach, before eating anything.'
              : 'Take your medicine on an empty stomach, before eating anything — then tap below.',
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: Colors.white.withValues(alpha: 0.88),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        PillButton(
          variant: PillVariant.onPrimary,
          leadingIcon: true,
          icon: isVot ? Icons.videocam_rounded : Icons.check_circle_rounded,
          label: isVot ? 'Record & take my dose' : 'Mark dose as taken',
          onPressed: onPressed,
        ),
      ],
    );
  }

  /// Already taken: confirmation + where it stands (plain log, or VOT review).
  Widget _todayDoneCard(AppPalette p, MedicationsProvider meds) {
    final today = DateTime.now();
    final votStatus = meds.todaysVotStatus;

    IconData icon = Icons.check_circle_rounded;
    Color tone = p.success;
    Color toneBg = p.successBg;
    String title = 'Dose taken today';
    String subtitle = 'Logged — your clinic can see it. See you tomorrow!';

    if (meds.isDayFlagged(today)) {
      icon = Icons.flag_rounded;
      tone = p.warning;
      toneBg = p.warningBg;
      title = 'Dose under review';
      subtitle = 'Your clinic is reviewing today\'s dose.';
    } else if (votStatus == 'uploading') {
      icon = Icons.cloud_upload_outlined;
      tone = p.warning;
      toneBg = p.warningBg;
      title = 'Recorded — uploading';
      subtitle = 'Your recording will reach your nurse once you\'re online.';
    } else if (votStatus == 'pending') {
      icon = Icons.hourglass_top_rounded;
      tone = p.warning;
      toneBg = p.warningBg;
      title = 'Waiting for nurse review';
      subtitle = 'You recorded today\'s dose — your nurse will verify it.';
    } else if (votStatus == 'verified') {
      icon = Icons.verified_rounded;
      title = 'Verified by your nurse';
      subtitle = 'Today\'s dose is confirmed. Well done!';
    } else if (votStatus == 'rejected' || votStatus == 'resubmission_required') {
      icon = Icons.support_agent_rounded;
      tone = p.warning;
      toneBg = p.warningBg;
      title = 'Your nurse couldn’t verify it';
      subtitle = 'No need to record again — talk to your nurse if you took it.';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Row(
        children: [
          PulseOnChange(
            trigger: title,
            child: IconCircle(
              icon: icon,
              size: 46,
              color: tone,
              background: toneBg,
              iconSize: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow("TODAY'S DOSE", color: p.textTertiary),
                const SizedBox(height: 3),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12.5, height: 1.35, color: p.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Follow-up ----------

  Widget _buildFollowUpCard(AppPalette p, MedicationsProvider meds) {
    return SurfaceCard(
      radius: AppRadius.card,
      child: _followUpContent(p, meds),
    );
  }

  Widget _followUpContent(AppPalette p, MedicationsProvider meds) {
    final status = meds.nextFollowUpStatus;
    final isOverdue = status == 'overdue';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconCircle(icon: Icons.event_rounded, size: 38),
            const SizedBox(width: 10),
            const Expanded(child: Eyebrow('NEXT FOLLOW-UP')),
            if (status == 'overdue' || status == 'due')
              StatusChip(
                label: isOverdue ? 'Overdue' : 'Soon',
                icon: isOverdue
                    ? Icons.priority_high_rounded
                    : Icons.schedule_rounded,
                color: isOverdue ? p.danger : p.warning,
                background: isOverdue ? p.dangerBg : p.warningBg,
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          meds.nextFollowUpDate != null
              ? _formatFollowUpDate(meds.nextFollowUpDate!)
              : 'No follow-up scheduled',
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          isOverdue
              ? 'A follow-up is overdue — contact your clinic.'
              : status == 'due'
                  ? 'Your check-up is coming up soon.'
                  : 'Keep your review appointments on schedule.',
          style: TextStyle(color: p.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.subtle,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: p.borderLight),
          ),
          child: Row(
            children: [
              IconCircle(
                icon: Icons.medication_rounded,
                size: 34,
                background: p.card,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Eyebrow('MEDICATION PLAN'),
                    const SizedBox(height: 2),
                    Text(
                      meds.upcomingMedicationNames.isNotEmpty
                          ? meds.upcomingMedicationNames
                          : 'Your medication list will appear here.',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------- Video-Observed Therapy ----------

  /// Where the latest recorded dose stands with the nurse. When the nurse
  /// could not verify a recording (or it never arrived), this explains it and
  /// points the patient to their nurse — a dose is never recorded twice, since
  /// the medicine may already have been taken.
  Widget _buildVotCard(BuildContext context, AppPalette p, MedicationsProvider meds) {
    final unverified = meds.unverifiedDose;
    final today = meds.votStatusOn(DateTime.now());

    final Color tone;
    final Color toneBg;
    final IconData icon;
    final String title;
    final String body;

    if (unverified != null) {
      final note = unverified.reviewReason?.trim();
      tone = p.warning;
      toneBg = p.warningBg;
      icon = Icons.support_agent_rounded;
      title = unverified.verificationStatus == 'awaiting_proof'
          ? 'Video for ${unverified.formattedDate} not received'
          : '${unverified.formattedDate} couldn’t be verified';
      body = [
        if (note != null && note.isNotEmpty) 'Your nurse: $note',
        'You don’t need to record it again. If you took your medicine, '
            'please let your nurse know.',
      ].join('\n');
    } else if (today == 'verified') {
      tone = p.success;
      toneBg = p.successBg;
      icon = Icons.verified_rounded;
      title = 'Today’s dose was verified';
      body = 'Your nurse confirmed your recording. Great job!';
    } else if (today == 'pending') {
      tone = p.info;
      toneBg = p.infoBg;
      icon = Icons.hourglass_top_rounded;
      title = 'Waiting for nurse review';
      body = 'Today’s recording was sent. It already counts toward your '
          'treatment while your nurse checks it.';
    } else if (today == 'uploading') {
      tone = p.textSecondary;
      toneBg = p.subtle;
      icon = Icons.cloud_upload_outlined;
      title = 'Recording not sent yet';
      body = 'It will upload automatically when you are back online.';
    } else {
      tone = p.primaryStrong;
      toneBg = p.primarySoft;
      icon = Icons.videocam_rounded;
      title = 'Video-observed therapy';
      body = 'Record yourself taking each dose when your alarm rings.';
    }

    return SurfaceCard(
      radius: AppRadius.card,
      borderColor: unverified != null ? p.warning.withValues(alpha: 0.4) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PulseOnChange(
                trigger: title,
                child: IconCircle(
                  icon: icon,
                  size: 44,
                  color: tone,
                  background: toneBg,
                  iconSize: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Eyebrow('NURSE REVIEW'),
                    const SizedBox(height: 3),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      body,
                      style: TextStyle(fontSize: 12.5, height: 1.4, color: p.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- Last 14 days (activity meter) ----------

  List<BarDatum> _dayBars(AppPalette p, List<(DateTime, DayStatus)> days) {
    return [
      for (final (day, s) in days)
        switch (s) {
          DayStatus.taken => BarDatum(
              1,
              label: weekdayInitials[day.weekday - 1],
            ),
          DayStatus.held => BarDatum(
              0.62,
              color: p.warning.withValues(alpha: 0.75),
              marker: Icons.flag_rounded,
              label: weekdayInitials[day.weekday - 1],
            ),
          DayStatus.missed => BarDatum(
              0.14,
              color: p.danger.withValues(alpha: 0.55),
              marker: Icons.close_rounded,
              label: weekdayInitials[day.weekday - 1],
            ),
          DayStatus.pending => BarDatum(
              0.3,
              label: weekdayInitials[day.weekday - 1],
            ),
          DayStatus.none => BarDatum(
              0,
              color: p.borderLight,
              label: weekdayInitials[day.weekday - 1],
            ),
        },
    ];
  }

  Widget _buildActivityChart(AppPalette p, MedicationsProvider meds) {
    final days = lastDays(meds, 14);
    final taken = days
        .where((d) => d.$2 == DayStatus.taken || d.$2 == DayStatus.held)
        .length;
    final expected = days
        .where((d) =>
            d.$2 == DayStatus.taken ||
            d.$2 == DayStatus.held ||
            d.$2 == DayStatus.missed)
        .length;

    return ChartCard(
      title: 'Last 14 days',
      unit: 'daily doses',
      summary: expected == 0
          ? 'No doses expected yet'
          : '$taken of $expected days taken',
      empty: days.every((d) => d.$2 == DayStatus.none),
      emptyText: 'Your daily doses will appear here once your treatment starts.',
      trailing: _TrendBadge(meds: meds),
      chart: (context, visible) => ActivityBars(
        bars: _dayBars(p, days),
        highlight: days.length - 1,
        height: 104,
        run: visible,
      ),
      footer: Wrap(
        spacing: 14,
        runSpacing: 6,
        children: [
          _LegendDot(color: p.chartMuted, label: 'Taken'),
          _LegendDot(color: p.primary, label: 'Today'),
          _LegendIcon(icon: Icons.flag_rounded, color: p.warning, label: 'Needs attention'),
          _LegendIcon(icon: Icons.close_rounded, color: p.danger, label: 'Missed'),
        ],
      ),
    );
  }

  // ---------- Treatment calendar ----------

  /// The month grid from the Calendar tab, simplified: the same taken /
  /// pending / missed coloring the clinic sees, with a legend underneath.
  Widget _buildTreatmentCalendar(AppPalette p, MedicationsProvider meds) {
    final firstOfMonth = DateTime(_month.year, _month.month);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leadingBlanks = firstOfMonth.weekday % 7; // Sunday-first

    return SurfaceCard(
      radius: AppRadius.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconCircle(icon: Icons.calendar_month_rounded, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: AnimatedSwitcher(
                  duration: Motion.medium,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previous, ?current],
                  ),
                  child: Text(
                    _monthLabel,
                    key: ValueKey(_month),
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ),
              CircleIconButton(
                icon: Icons.chevron_left_rounded,
                tooltip: 'Previous month',
                tone: CircleTone.soft,
                size: 40,
                onPressed: () => _changeMonth(-1),
              ),
              const SizedBox(width: 8),
              CircleIconButton(
                icon: Icons.chevron_right_rounded,
                tooltip: 'Next month',
                tone: CircleTone.soft,
                size: 40,
                onPressed: _canGoForward ? () => _changeMonth(1) : null,
              ),
            ],
          ),
          const SizedBox(height: 14),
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
          const SizedBox(height: 6),
          // The grid slides in from the side of the month change.
          AnimatedSwitcher(
            duration: Motion.reduced(context) ? Duration.zero : Motion.medium,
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
              childAspectRatio: 1.0,
              children: [
                for (var i = 0; i < leadingBlanks; i++) const SizedBox.shrink(),
                for (var day = 1; day <= daysInMonth; day++)
                  _buildDayCell(p, meds, DateTime(_month.year, _month.month, day)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: p.borderLight),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              _LegendDot(color: p.primary, label: 'Taken'),
              _LegendDot(color: p.warning, label: 'Flagged', ring: true),
              _LegendDot(color: p.primaryTint, label: 'Due today'),
              _LegendDot(color: p.danger, label: 'Missed'),
              _LegendDot(color: p.primaryStrong, label: 'Today', ring: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDayCell(AppPalette p, MedicationsProvider meds, DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isToday = day == today;
    final isFuture = day.isAfter(today);
    final beforeStart = day.isBefore(meds.regimenStart);

    final doses = meds.dosesOnDay(day);
    final taken = doses.isNotEmpty;
    // Flagged, or a VOT dose that still needs (new) proof.
    final flagged = taken && meds.isDayHeld(day);
    // Today with nothing recorded yet is "due", not missed.
    final due = isToday && !beforeStart && meds.logsOnDay(day).isEmpty;
    final missed = !taken && !isFuture && !beforeStart && !due;

    Color background = Colors.transparent;
    Color foreground = p.textPrimary;
    Color borderColor = Colors.transparent;

    if (due) {
      background = p.primarySoft;
      foreground = p.primaryStrong;
    } else if (taken && !flagged) {
      background = p.primary;
      foreground = p.onPrimary;
    } else if (flagged) {
      background = p.warningBg;
      foreground = p.warning;
      borderColor = p.warning.withValues(alpha: 0.6);
    } else if (missed) {
      background = p.dangerBg;
      foreground = p.danger;
      borderColor = p.danger.withValues(alpha: 0.35);
    } else {
      // Future days and days before the regimen started.
      foreground = p.textMuted;
    }

    return Container(
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
        border: Border.all(
          color: isToday ? p.primaryStrong : borderColor,
          width: isToday ? 2 : 1,
        ),
      ),
      // Scales down rather than overflowing when the system text size is
      // large or the phone is narrow.
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                color: foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------- Today ----------

  /// A slim schedule of today's remaining doses.
  Widget _buildTodayDoses(AppPalette p, List<Alarm> alarms) {
    return SurfaceCard(
      radius: AppRadius.card,
      padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Eyebrow('TODAY'),
          const SizedBox(height: 8),
          for (var i = 0; i < alarms.length; i++)
            FadeSlideIn(
              index: 8 + i,
              offset: 10,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: p.primarySoft,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        alarms[i].displayTime,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: p.primaryStrong,
                          fontFeatures: AppType.tabular,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            alarms[i].medicationName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                          Text(
                            alarms[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: p.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => widget.onViewChange?.call('reminder'),
                      child: const Text('Details'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------- Detail screens (tiles morph into these) ----------

  void _goCalendar() => widget.onViewChange?.call('calendar');

  void _openCourseDetail(String daysLabel) {
    _openDetail(
      MetricDetailPage(
        heroTag: _tagCourse,
        light: 'Course',
        bold: 'Progress',
        icon: Icons.donut_large_rounded,
        subtitle: 'How much of your scheduled treatment course has passed.',
        ctaLabel: 'Open calendar',
        ctaIcon: Icons.calendar_month_rounded,
        onCta: _goCalendar,
        hero: (context) {
          final m = context.watch<MedicationsProvider>();
          final p = context.palette;
          return RevealOnView(
            builder: (context, visible) => Column(
              children: [
                ProgressRing(
                  value: m.progressPercentage / 100,
                  size: 200,
                  stroke: 16,
                  run: visible,
                  center: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CountUp(
                        value: m.progressPercentage,
                        run: visible,
                        suffix: '%',
                        style: AppType.metric(p.textPrimary, size: 44),
                      ),
                      Text(
                        'of the course',
                        style: TextStyle(fontSize: 12.5, color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  daysLabel,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
              ],
            ),
          );
        },
        body: (context) {
          final m = context.watch<MedicationsProvider>();
          final p = context.palette;
          return SurfaceCard(
            radius: AppRadius.card,
            child: Row(
              children: [
                IconCircle(icon: Icons.flag_circle_rounded, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    m.treatmentEndDate != null
                        ? 'Your course is scheduled to finish on '
                            '${_formatFollowUpDate(m.treatmentEndDate!)}. '
                            'Complete your full course for successful recovery.'
                        : 'Complete your full course for successful recovery.',
                    style: TextStyle(fontSize: 13.5, height: 1.45, color: p.textBody),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openStreakDetail() {
    _openDetail(
      MetricDetailPage(
        heroTag: _tagStreak,
        light: 'Your',
        bold: 'Streak',
        icon: Icons.local_fire_department_rounded,
        subtitle: 'Days in a row, ending today, with a dose taken.',
        ctaLabel: 'Open calendar',
        ctaIcon: Icons.calendar_month_rounded,
        onCta: _goCalendar,
        hero: (context) {
          final m = context.watch<MedicationsProvider>();
          final p = context.palette;
          final days = lastDays(m, 30);
          return RevealOnView(
            builder: (context, visible) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    CountUp(
                      value: m.currentStreak,
                      run: visible,
                      style: AppType.metric(p.textPrimary, size: 56),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      m.currentStreak == 1 ? 'day in a row' : 'days in a row',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Last 30 days',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Semantics(
                  label: '${days.where((d) => d.$2 == DayStatus.taken || d.$2 == DayStatus.held).length} '
                      'of the last 30 days had a dose taken',
                  excludeSemantics: true,
                  child: ActivityBars(
                    bars: [
                      for (final b in _dayBars(p, days))
                        BarDatum(b.value, color: b.color, marker: b.marker),
                    ],
                    highlight: days.length - 1,
                    height: 120,
                    maxBarWidth: 8,
                    run: visible,
                  ),
                ),
              ],
            ),
          );
        },
        body: (context) => _InfoNote(
          icon: Icons.info_outline_rounded,
          text: 'Today counts once your dose is logged — until then your '
              'streak runs up to yesterday, so it does not reset each morning.',
        ),
      ),
    );
  }

  void _openAdherenceDetail() {
    _openDetail(
      MetricDetailPage(
        heroTag: _tagAdherence,
        light: 'Dose',
        bold: 'Adherence',
        icon: Icons.insights_rounded,
        subtitle: 'The share of days a dose was expected that one was taken — '
            'the same figure your clinic sees.',
        ctaLabel: 'Open calendar',
        ctaIcon: Icons.calendar_month_rounded,
        onCta: _goCalendar,
        hero: (context) {
          final m = context.watch<MedicationsProvider>();
          final p = context.palette;
          final weekly = weeklyAdherence(m);
          return RevealOnView(
            builder: (context, visible) => Column(
              children: [
                ProgressRing(
                  value: m.adherenceRate / 100,
                  size: 180,
                  stroke: 16,
                  run: visible,
                  center: CountUp(
                    value: m.adherenceRate.round(),
                    run: visible,
                    suffix: '%',
                    style: AppType.metric(p.textPrimary, size: 42),
                  ),
                ),
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Weekly adherence · %',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    weekly.length >= 2
                        ? 'Drag along the line to see each week.'
                        : 'Your weekly trend appears after two weeks of treatment.',
                    style: TextStyle(fontSize: 12, color: p.textTertiary),
                  ),
                ),
                if (weekly.length >= 2) ...[
                  const SizedBox(height: 30),
                  Semantics(
                    label: 'Weekly adherence from '
                        '${weekly.first.percent.round()}% to '
                        '${weekly.last.percent.round()}%',
                    excludeSemantics: true,
                    child: Sparkline(
                      values: [for (final w in weekly) w.percent],
                      labels: [
                        for (final w in weekly) 'Week of ${shortDate(w.weekStart)}',
                      ],
                      format: (v) => '${v.round()}%',
                      max: 100,
                      height: 90,
                      interactive: true,
                      run: visible,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  void _openFollowUpDetail() {
    _openDetail(
      MetricDetailPage(
        heroTag: _tagFollowUp,
        light: 'Next',
        bold: 'Follow-up',
        icon: Icons.event_rounded,
        subtitle: 'Your next review appointment at the clinic.',
        ctaLabel: 'Got it',
        hero: (context) => _followUpContent(
          context.palette,
          context.watch<MedicationsProvider>(),
        ),
      ),
    );
  }

  String _weekdayName(int weekday) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[weekday - 1];
  }

  String _monthName(int month) {
    const names = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return names[month - 1];
  }

  String get _monthLabel {
    return '${_monthName(_month.month)} ${_month.year}';
  }
}

// =====================================================================
// Pieces
// =====================================================================

/// The hero visual: a soft halo, the course-progress ring and a glossy
/// sphere in the brand greens, with the percentage counted up inside.
/// Tapping it morphs into the course detail.
class _CourseOrb extends StatelessWidget {
  final double size;
  final int percent;
  final bool run;
  final VoidCallback onTap;

  const _CourseOrb({
    required this.size,
    required this.percent,
    required this.run,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sphere = size - 44;

    return Semantics(
      button: true,
      label: 'Course progress $percent percent. Open details.',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // Halo.
              Container(
                width: size * 1.3,
                height: size * 1.3,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      p.primaryTint.withValues(alpha: 0.7),
                      p.primaryTint.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              ProgressRing(
                value: percent / 100,
                size: size,
                stroke: 13,
                run: run,
              ),
              // Glossy sphere: light from the top-left for a 3D feel.
              MorphHero(
                tag: _tagCourse,
                color: p.primarySoft,
                radius: sphere / 2,
                child: Container(
                  width: sphere,
                  height: sphere,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(-0.35, -0.45),
                      radius: 0.95,
                      colors: [Colors.white, p.primarySoft, p.primaryTint],
                      stops: const [0, 0.55, 1],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.primaryStrong.withValues(alpha: 0.22),
                        blurRadius: 30,
                        spreadRadius: -6,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CountUp(
                        value: percent,
                        run: run,
                        suffix: '%',
                        style: AppType.metric(p.primaryStrong, size: sphere * 0.24),
                      ),
                      Text(
                        'course done',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.textBody,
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
    );
  }
}

/// Small frosted card floating over the hero.
class _HeroGlass extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String label;
  final Widget child;

  const _HeroGlass({
    required this.icon,
    required this.label,
    required this.child,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: iconColor ?? p.primary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

/// This week vs last week, as an arrow chip that pulses when it changes.
class _TrendBadge extends StatelessWidget {
  final MedicationsProvider meds;

  const _TrendBadge({required this.meds});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final weekly = weeklyAdherence(meds, weeks: 2);
    if (weekly.length < 2) return const SizedBox.shrink();
    final delta = (weekly.last.percent - weekly.first.percent).round();
    if (delta == 0) {
      return StatusChip(
        label: 'Steady',
        icon: Icons.trending_flat_rounded,
        color: p.textSecondary,
        background: p.subtle,
        dense: true,
      );
    }
    final up = delta > 0;
    return Semantics(
      label: 'Adherence ${up ? 'up' : 'down'} ${delta.abs()} percent from last week',
      excludeSemantics: true,
      child: StatusChip(
        label: '${up ? '▲' : '▼'} ${delta.abs()}%',
        color: up ? p.success : p.danger,
        background: up ? p.successBg : p.dangerBg,
        dense: true,
      ),
    );
  }
}

class _InfoNote extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoNote({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard(
      radius: AppRadius.card,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconCircle(icon: icon, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13.5, height: 1.45, color: p.textBody),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final bool ring;

  const _LegendDot({
    required this.color,
    required this.label,
    this.ring = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: ring ? Colors.transparent : color,
            shape: BoxShape.circle,
            border: ring ? Border.all(color: color, width: 2) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: context.palette.textSecondary),
        ),
      ],
    );
  }
}

class _LegendIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;

  const _LegendIcon({
    required this.icon,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: context.palette.textSecondary),
        ),
      ],
    );
  }
}
