import 'package:flutter/material.dart';

import '../../utils/app_colors.dart';
import '../stats_models.dart';
import '../stats_period.dart';
import '../stats_service.dart';

/// "83%" or "—" when there's nothing to divide by.
String pct(double? v) => v == null ? '—' : '${(v * 100).round()}%';

/// Chips to choose the period shown.
class PeriodPicker extends StatelessWidget {
  final StatsPeriod value;
  final ValueChanged<StatsPeriod> onChanged;
  const PeriodPicker({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final p in StatsPeriod.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(p.label),
                selected: p == value,
                onSelected: (_) => onChanged(p),
                selectedColor: AppColors.primary.withValues(alpha: 0.15),
                labelStyle: TextStyle(
                  fontWeight: p == value ? FontWeight.w700 : FontWeight.w500,
                  color: p == value ? AppColors.primaryDark : AppColors.textSecondary,
                ),
                side: BorderSide(
                    color: p == value ? AppColors.primary : AppColors.divider),
                showCheckmark: false,
              ),
            ),
        ],
      ),
    );
  }
}

/// One headline number.
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String? hint;
  final Color? color;
  const StatTile(
      {super.key, required this.label, required this.value, this.hint, this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: color ?? AppColors.textPrimary)),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint!,
                style:
                    const TextStyle(fontSize: 11, color: AppColors.textMuted)),
          ],
        ],
      ),
    );
  }
}

/// A two-column grid of [StatTile]s.
class StatGrid extends StatelessWidget {
  final List<StatTile> tiles;
  const StatGrid({super.key, required this.tiles});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 600 ? 4 : 2;
      final w = (c.maxWidth - (cols - 1) * 10) / cols;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [for (final t in tiles) SizedBox(width: w, child: t)],
      );
    });
  }
}

/// The standard tiles for a set of totals.
List<StatTile> totalsTiles(StatTotals t) => [
      StatTile(label: 'Sessions', value: '${t.sessions}', hint: 'with bookings'),
      StatTile(
          label: 'Bookings',
          value: '${t.booked}',
          hint: t.avgPerSession == null
              ? null
              : '${t.avgPerSession!.toStringAsFixed(1)} per session'),
      StatTile(
          label: 'Attendance',
          value: pct(t.attendanceRate),
          color: AppColors.success,
          hint: '${t.attended} came · ${t.noShow} no-show'),
      StatTile(
          label: 'Fill rate',
          value: pct(t.fillRate),
          color: AppColors.primary,
          hint: t.seats == 0 ? null : '${t.seatsBooked} of ${t.seats} seats'),
      StatTile(
          label: 'Cancelled',
          value: '${t.cancelled}',
          hint: t.coachCancelled == 0
              ? 'by members'
              : 'by members · ${t.coachCancelled} by coach'),
      StatTile(
          label: 'Not marked',
          value: '${t.unmarked}',
          color: t.unmarked > 0 ? AppColors.warning : null,
          hint: 'attendance not recorded'),
    ];

/// White card with a title, used for each section.
class StatSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  const StatSection(
      {super.key, required this.title, this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary)),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle!,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// A horizontal bar per group: bookings (bar length) plus attendance and
/// fill rate. Tapping a row calls [onTap] when given.
class GroupBars extends StatelessWidget {
  final List<StatGroup> groups;
  final int? limit;
  final void Function(StatGroup)? onTap;
  const GroupBars({super.key, required this.groups, this.limit, this.onTap});

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) return const EmptyStats();
    final shown = limit == null ? groups : groups.take(limit!).toList();
    final max = shown
        .map((g) => g.totals.booked)
        .fold<int>(0, (a, b) => b > a ? b : a);
    return Column(
      children: [
        for (final g in shown)
          InkWell(
            onTap: onTap == null ? null : () => onTap!(g),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(g.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary)),
                      ),
                      Text(
                          '${g.totals.booked} booked · ${pct(g.totals.attendanceRate)} came'
                          '${g.totals.fillRate == null ? '' : ' · ${pct(g.totals.fillRate)} full'}',
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.textSecondary)),
                      if (onTap != null)
                        const Icon(Icons.chevron_right,
                            size: 18, color: AppColors.textMuted),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: max == 0 ? 0 : g.totals.booked / max,
                      minHeight: 8,
                      backgroundColor: AppColors.surface,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Bookings per month as vertical bars, attended shown as the darker part.
class MonthlyTrend extends StatelessWidget {
  final List<String> months;
  final List<SessionStat> sessions;
  const MonthlyTrend({super.key, required this.months, required this.sessions});

  @override
  Widget build(BuildContext context) {
    final byMonth = {for (final m in months) m: StatTotals()};
    for (final s in sessions) {
      byMonth[s.month]?.add(s);
    }
    final max = byMonth.values
        .map((t) => t.booked)
        .fold<int>(0, (a, b) => b > a ? b : a);
    const barArea = 110.0;
    return Column(
      children: [
        SizedBox(
          height: barArea + 40,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final m in months)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text('${byMonth[m]!.booked}',
                            style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary)),
                        const SizedBox(height: 4),
                        _bar(byMonth[m]!, max, barArea),
                        const SizedBox(height: 6),
                        Text(monthLabel(m).split(' ').first,
                            style: const TextStyle(
                                fontSize: 11, color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Legend(color: AppColors.primary, label: 'Booked'),
            SizedBox(width: 16),
            _Legend(color: AppColors.primaryDark, label: 'Attended'),
          ],
        ),
      ],
    );
  }

  Widget _bar(StatTotals t, int max, double area) {
    final h = max == 0 ? 0.0 : area * t.booked / max;
    final attendedH = t.booked == 0 ? 0.0 : h * t.attended / t.booked;
    return Container(
      height: h < 2 && t.booked > 0 ? 2 : h,
      constraints: const BoxConstraints(maxWidth: 36),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.35),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      ),
      alignment: Alignment.bottomCenter,
      child: Container(height: attendedH, color: AppColors.primaryDark),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  const _Legend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                  fontSize: 11, color: AppColors.textSecondary)),
        ],
      );
}

class EmptyStats extends StatelessWidget {
  final String message;
  const EmptyStats({super.key, this.message = 'No sessions in this period yet.'});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(message,
            style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
      );
}

/// Shown under the period picker on every stats screen.
class StatsFootnote extends StatelessWidget {
  const StatsFootnote({super.key});

  @override
  Widget build(BuildContext context) => const Text(
        'Covers sessions up to today. Attendance counts only bookings the '
        'coach marked.',
        style: TextStyle(fontSize: 12, color: AppColors.textMuted),
      );
}

const weekdayNames = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
];
