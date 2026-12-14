import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/symptom_catalog.dart';
import '../models/symptom_log.dart';
import '../providers/symptoms_provider.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/charts/chart_card.dart';
import '../widgets/charts/donut_chart.dart';
import '../widgets/layout/page_header.dart';
import '../widgets/layout/responsive.dart';
import '../widgets/motion.dart';
import '../widgets/ui/buttons.dart';
import '../widgets/ui/editorial.dart';
import '../widgets/ui/surfaces.dart';

/// Symptom Monitor — the patient reports TB symptoms and medication side
/// effects so their clinic can watch for adverse reactions and treatment
/// response. A dangerous or "severe" report warns the patient to seek care and
/// alerts the clinic (handled by the backend).
class SymptomsPage extends StatefulWidget {
  final ValueChanged<String>? onViewChange;

  const SymptomsPage({super.key, this.onViewChange});

  @override
  State<SymptomsPage> createState() => _SymptomsPageState();
}

class _SymptomsPageState extends State<SymptomsPage> {
  /// Slug → the severity the patient picked for it.
  final Map<String, SymptomSeverity> _selected = {};
  final TextEditingController _notes = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _submitting = false;

  /// Bumped after a report is sent so the button flashes its checkmark.
  int _sentTick = 0;

  /// History filter, set by tapping a severity in the breakdown chart.
  String? _severityFilter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<SymptomsProvider>();
      if (provider.history.isEmpty) provider.load();
    });
  }

  @override
  void dispose() {
    _notes.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_selected.isEmpty || _submitting) return;
    final provider = context.read<SymptomsProvider>();
    final messenger = ScaffoldMessenger.of(context);

    setState(() => _submitting = true);
    try {
      final redFlag = await provider.report(
        symptoms: _selected.entries
            .map((e) => ReportedSymptom(e.key, e.value))
            .toList(),
        notes: _notes.text,
      );
      if (!mounted) return;
      setState(() {
        _selected.clear();
        _notes.clear();
        _submitting = false;
        _sentTick++;
      });
      if (redFlag) {
        await _showUrgentDialog();
      } else {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Thanks — your clinic can now see this report.'),
          ),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(e.displayMessage),
          backgroundColor: context.palette.danger,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Could not send your report. Please check your connection and try again.',
          ),
        ),
      );
    }
  }

  Future<void> _showUrgentDialog() async {
    final p = context.palette;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: p.danger, size: 40),
        title: const Text('Please contact your clinic'),
        content: const Text(
          'Some of what you reported can be serious. Your report was sent to '
          'your DOTS center, but please contact them or seek care now — do not '
          'wait for your next visit.',
          textAlign: TextAlign.center,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('I understand'),
          ),
        ],
      ),
    );
  }

  void _toggle(SymptomItem item) {
    setState(() {
      if (_selected.containsKey(item.slug)) {
        _selected.remove(item.slug);
      } else {
        _selected[item.slug] = SymptomSeverity.mild;
      }
    });
  }

  void _scrollToTop() => _scroll.animateTo(
    0,
    duration: Motion.of(context, Motion.slow),
    curve: Motion.emphasized,
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final provider = context.watch<SymptomsProvider>();

    return PageScroll(
      controller: _scroll,
      children: [
        const PageHeader(
          light: 'Symptom',
          bold: 'Monitor',
          icon: Icons.monitor_heart_rounded,
          subtitle:
              'Tell your clinic how you feel — your TB symptoms and any '
              'side effects from your medicine.',
        ),
        const SizedBox(height: AppSpace.md),
        FadeSlideIn(index: 2, child: _infoCard(p)),
        const SizedBox(height: AppSpace.lg),
        for (var g = 0; g < symptomCatalog.length; g++) ...[
          FadeSlideIn(index: 3 + g, child: _groupSection(p, symptomCatalog[g])),
          const SizedBox(height: AppSpace.lg),
        ],
        _notesField(p),
        const SizedBox(height: AppSpace.md),
        _submitButton(p),
        const SizedBox(height: AppSpace.xl),
        _historySection(p, provider),
      ],
    );
  }

  Widget _infoCard(AppPalette p) {
    return GlassCard(
      radius: AppRadius.xxl,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconCircle(
            icon: Icons.info_outline_rounded,
            size: 34,
            color: p.info,
            background: p.infoBg,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Tap anything you feel and choose how strong it is. This does not '
              'replace a visit — if you feel very unwell, contact your clinic.',
              style: TextStyle(fontSize: 12.5, height: 1.45, color: p.textBody),
            ),
          ),
        ],
      ),
    );
  }

  /// A group: its title, a 2-column grid of symptom cards, then — once any
  /// are picked — a "How strong?" panel to rate each one.
  Widget _groupSection(AppPalette p, SymptomGroup group) {
    final picked = group.items
        .where((i) => _selected.containsKey(i.slug))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          group.title,
          trailing: picked.isEmpty
              ? null
              : StatusChip(
                  label: '${picked.length} selected',
                  icon: Icons.check_rounded,
                  color: p.primaryStrong,
                  background: p.primarySoft,
                  dense: true,
                ),
        ),
        for (var r = 0; r < group.items.length; r += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _symptomCard(p, group.items[r])),
                  const SizedBox(width: 10),
                  Expanded(
                    child: r + 1 < group.items.length
                        ? _symptomCard(p, group.items[r + 1])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        AnimatedSize(
          duration: Motion.of(context, Motion.morph),
          curve: Motion.emphasized,
          alignment: Alignment.topCenter,
          child: picked.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: SurfaceCard(
                    radius: AppRadius.xxl,
                    color: p.primarySoft.withValues(alpha: 0.55),
                    borderColor: p.primaryTint,
                    elevation: Elevation.flat,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Eyebrow('HOW STRONG IS IT?'),
                        const SizedBox(height: 10),
                        for (final item in picked)
                          FadeSlideIn(
                            key: ValueKey(item.slug),
                            offset: 8,
                            child: _severityRow(p, item),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _symptomCard(AppPalette p, SymptomItem item) {
    final selected = _selected.containsKey(item.slug);

    return Semantics(
      button: true,
      selected: selected,
      label:
          '${item.label}${item.redFlag ? ', tell your clinic if you feel this' : ''}',
      excludeSemantics: true,
      child: PressableScale(
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.emphasized,
          decoration: BoxDecoration(
            color: selected ? p.primarySoft : p.card,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: selected ? p.primary : p.borderLight,
              width: selected ? 1.6 : 1,
            ),
            boxShadow: selected ? null : p.cardShadow,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              onTap: () => _toggle(item),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconCircle(
                          icon: item.icon,
                          size: 38,
                          color: selected ? Colors.white : p.textSecondary,
                          background: selected ? p.primary : p.subtle,
                        ),
                        const Spacer(),
                        AnimatedSwitcher(
                          duration: Motion.of(context, Motion.fast),
                          transitionBuilder: (child, a) =>
                              ScaleTransition(scale: a, child: child),
                          child: Icon(
                            selected
                                ? Icons.check_circle_rounded
                                : Icons.circle_outlined,
                            key: ValueKey(selected),
                            size: 22,
                            color: selected ? p.primary : p.borderStrong,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    if (item.redFlag) ...[
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.warning_amber_rounded,
                              size: 13,
                              color: p.warning,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Tell your clinic if you feel this',
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.3,
                                color: p.warning,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _severityRow(AppPalette p, SymptomItem item) {
    final severity = _selected[item.slug];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(item.icon, size: 16, color: p.primaryStrong),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove ${item.label}',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: p.textTertiary,
                ),
                onPressed: () => _toggle(item),
              ),
            ],
          ),
          Row(
            children: [
              for (final level in SymptomSeverity.values) ...[
                Expanded(
                  child: _severityChip(p, item.slug, level, severity == level),
                ),
                if (level != SymptomSeverity.severe) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _severityChip(
    AppPalette p,
    String slug,
    SymptomSeverity level,
    bool on,
  ) {
    final tone = _severityTone(p, level);
    return Semantics(
      button: true,
      selected: on,
      label: '${level.label} severity',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => setState(() => _selected[slug] = level),
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? tone : p.card,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: on ? tone : p.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // A level marker (1–3 bars) so severity never rests on color.
              for (var i = 0; i <= level.index; i++)
                Container(
                  width: 3,
                  height: 6.0 + i * 3,
                  margin: const EdgeInsets.only(right: 2),
                  decoration: BoxDecoration(
                    color: on ? Colors.white : tone,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  level.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _severityTone(AppPalette p, SymptomSeverity level) => switch (level) {
    SymptomSeverity.mild => p.success,
    SymptomSeverity.moderate => p.warning,
    SymptomSeverity.severe => p.danger,
  };

  Widget _notesField(AppPalette p) {
    return TextField(
      controller: _notes,
      maxLines: 3,
      maxLength: 1000,
      style: TextStyle(color: p.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        hintText: 'Anything else you want your clinic to know? (optional)',
        hintStyle: TextStyle(color: p.textTertiary, fontSize: 13.5),
        filled: true,
        fillColor: p.card,
        counterText: '',
        contentPadding: const EdgeInsets.all(18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          borderSide: BorderSide(color: p.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          borderSide: BorderSide(color: p.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          borderSide: BorderSide(color: p.primary, width: 1.6),
        ),
      ),
    );
  }

  Widget _submitButton(AppPalette p) {
    final count = _selected.length;
    final enabled = count > 0 && !_submitting;
    return PillButton(
      leadingIcon: true,
      icon: Icons.send_rounded,
      busy: _submitting,
      successTick: _sentTick,
      onPressed: enabled ? _submit : null,
      label: _submitting
          ? 'Sending…'
          : count == 0
          ? 'Select how you feel'
          : 'Report ${count == 1 ? '1 symptom' : '$count symptoms'}',
    );
  }

  // ---------- History ----------

  Widget _historySection(AppPalette p, SymptomsProvider provider) {
    final recent = provider.history.take(30).toList();
    final counts = {
      for (final s in ['mild', 'moderate', 'severe'])
        s: recent.where((l) => l.severity == s).length,
    };
    final flagged = recent.where((l) => l.redFlag).length;
    final shown = _severityFilter == null
        ? recent
        : recent.where((l) => l.severity == _severityFilter).toList();
    const order = ['mild', 'moderate', 'severe'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChartCard(
          title: 'Your recent reports',
          unit: 'last ${recent.isEmpty ? 30 : recent.length}',
          summary: recent.isEmpty
              ? 'No reports yet'
              : '${recent.length} reported · ${counts['severe']} severe'
                    '${flagged > 0 ? ' · $flagged to watch' : ''}',
          loading: provider.isLoading && provider.history.isEmpty,
          empty: !provider.isLoading && recent.isEmpty,
          emptyText: provider.error != null && recent.isEmpty
              ? provider.error!
              : 'Nothing reported yet. When you tell your clinic how you '
                    'feel, it will show here.',
          emptyAction: provider.error != null && recent.isEmpty
              ? PillButton(
                  expand: false,
                  height: 44,
                  variant: PillVariant.secondary,
                  leadingIcon: true,
                  icon: Icons.refresh_rounded,
                  label: 'Try again',
                  onPressed: provider.load,
                )
              : PillButton(
                  expand: false,
                  height: 44,
                  variant: PillVariant.secondary,
                  leadingIcon: true,
                  icon: Icons.arrow_upward_rounded,
                  label: 'Report how you feel',
                  onPressed: _scrollToTop,
                ),
          chart: (context, visible) => LayoutBuilder(
            builder: (context, c) {
              final size = (c.maxWidth * 0.36).clamp(96.0, 128.0);
              return Row(
                children: [
                  DonutChart(
                    size: size,
                    stroke: 13,
                    run: visible,
                    track: p.subtle,
                    selected: _severityFilter == null
                        ? null
                        : order.indexOf(_severityFilter!),
                    onSelect: (i) => setState(
                      () => _severityFilter = i == null ? null : order[i],
                    ),
                    segments: [
                      DonutSegment(
                        'Mild',
                        counts['mild']!.toDouble(),
                        p.success,
                      ),
                      DonutSegment(
                        'Moderate',
                        counts['moderate']!.toDouble(),
                        p.warning,
                      ),
                      DonutSegment(
                        'Severe',
                        counts['severe']!.toDouble(),
                        p.danger,
                      ),
                    ],
                    center: CountUp(
                      value: recent.length,
                      run: visible,
                      style: AppType.metric(p.textPrimary, size: 22),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      children: [
                        for (final s in order)
                          _SeverityRow(
                            label: _severityLabel(s),
                            count: counts[s]!,
                            color: switch (s) {
                              'severe' => p.danger,
                              'moderate' => p.warning,
                              _ => p.success,
                            },
                            level: order.indexOf(s),
                            selected: _severityFilter == s,
                            onTap: () => setState(
                              () => _severityFilter = _severityFilter == s
                                  ? null
                                  : s,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        if (recent.isNotEmpty) ...[
          const SizedBox(height: AppSpace.md),
          SectionHeader(
            _severityFilter == null
                ? 'All reports'
                : '${_severityLabel(_severityFilter!)} reports',
            trailing: _severityFilter == null
                ? null
                : ActionChip(
                    avatar: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: p.primaryStrong,
                    ),
                    label: const Text('Show all'),
                    onPressed: () => setState(() => _severityFilter = null),
                  ),
          ),
          AnimatedSize(
            duration: Motion.of(context, Motion.morph),
            curve: Motion.emphasized,
            alignment: Alignment.topCenter,
            child: Column(
              key: ValueKey(_severityFilter),
              children: [
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No ${_severityLabel(_severityFilter ?? '').toLowerCase()} reports.',
                      style: TextStyle(fontSize: 13, color: p.textSecondary),
                    ),
                  ),
                for (var i = 0; i < shown.length; i++)
                  FadeSlideIn(
                    key: ValueKey('${_severityFilter}_$i'),
                    delay: Duration(milliseconds: 40 * i.clamp(0, 10)),
                    offset: 10,
                    child: _historyTile(p, shown[i]),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _historyTile(AppPalette p, SymptomLog log) {
    final tone = switch (log.severity) {
      'severe' => p.danger,
      'moderate' => p.warning,
      _ => p.success,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: p.borderLight),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 34,
            decoration: BoxDecoration(
              color: tone,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  log.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _formatDate(log.recordedDate),
                  style: TextStyle(fontSize: 12, color: p.textTertiary),
                ),
              ],
            ),
          ),
          if (log.redFlag)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Tooltip(
                message: 'Your clinic was alerted',
                child: Icon(Icons.flag_rounded, size: 16, color: p.danger),
              ),
            ),
          StatusChip(
            label: _severityLabel(log.severity),
            color: tone,
            background: tone.withValues(alpha: 0.14),
            dense: true,
          ),
        ],
      ),
    );
  }

  String _severityLabel(String s) => switch (s) {
    'severe' => 'Severe',
    'moderate' => 'Moderate',
    'mild' => 'Mild',
    _ => s,
  };

  String _formatDate(DateTime d) {
    const months = [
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
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }
}

/// A severity line next to the breakdown donut; tap to filter the list.
class _SeverityRow extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final int level;
  final bool selected;
  final VoidCallback onTap;

  const _SeverityRow({
    required this.label,
    required this.count,
    required this.color,
    required this.level,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label: $count reports',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.medium),
        margin: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.12) : Colors.transparent,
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
                  for (var i = 0; i <= level; i++)
                    Container(
                      width: 3,
                      height: 6.0 + i * 3,
                      margin: const EdgeInsets.only(right: 2),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.textBody,
                      ),
                    ),
                  ),
                  PulseOnChange(
                    trigger: count,
                    child: Text(
                      '$count',
                      style: AppType.metric(p.textPrimary, size: 16),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
