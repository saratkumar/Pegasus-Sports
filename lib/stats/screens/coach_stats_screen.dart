import 'package:flutter/material.dart';

import '../../utils/app_colors.dart';
import '../../utils/time_utils.dart';
import '../stats_models.dart';
import '../stats_period.dart';
import '../stats_service.dart';
import '../widgets/stat_widgets.dart';

/// One coach's sessions: totals, monthly trend, best classes / days / times
/// and the most recent sessions. A trainer sees their own (the Stats tab);
/// admins open any coach from the admin stats screen.
class CoachStatsScreen extends StatefulWidget {
  final String coachName;

  /// True when pushed as its own page (admin drill-down) rather than shown
  /// as a tab.
  final bool standalone;
  final StatsPeriod initialPeriod;

  const CoachStatsScreen({
    super.key,
    required this.coachName,
    this.standalone = false,
    this.initialPeriod = StatsPeriod.thisMonth,
  });

  @override
  State<CoachStatsScreen> createState() => _CoachStatsScreenState();
}

class _CoachStatsScreenState extends State<CoachStatsScreen> {
  late StatsPeriod _period = widget.initialPeriod;
  late Future<List<SessionStat>> _future = _load();

  Future<List<SessionStat>> _load() =>
      StatsService.sessions(_period, coach: widget.coachName);

  void _setPeriod(StatsPeriod p) => setState(() {
        _period = p;
        _future = _load();
      });

  @override
  Widget build(BuildContext context) {
    final name = widget.coachName.trim();
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.standalone && name.isNotEmpty ? name : 'My Stats')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          setState(() => _future = _load());
          await _future;
        },
        child: FutureBuilder<List<SessionStat>>(
          future: _future,
          builder: (context, snap) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                PeriodPicker(value: _period, onChanged: _setPeriod),
                const SizedBox(height: 8),
                const StatsFootnote(),
                const SizedBox(height: 14),
                if (name.isEmpty)
                  const EmptyStats(
                      message: 'Your profile has no name, so no classes can '
                          'be matched to you.')
                else if (snap.connectionState != ConnectionState.done)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Center(
                        child: CircularProgressIndicator(
                            color: AppColors.primary)),
                  )
                else if (snap.hasError)
                  EmptyStats(message: 'Could not load stats: ${snap.error}')
                else
                  ..._content(snap.data!),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _content(List<SessionStat> sessions) {
    final totals = StatTotals.of(sessions);
    final months = _period.months();
    final byWeekday = groupSessions(
      sessions,
      (s) => '${s.day.weekday}',
      (s) => weekdayNames[s.day.weekday - 1],
    )..sort((a, b) => a.key.compareTo(b.key));

    return [
      StatGrid(tiles: totalsTiles(totals)),
      const SizedBox(height: 14),
      if (months.length > 1) ...[
        StatSection(
          title: 'Bookings by month',
          child: MonthlyTrend(months: months, sessions: sessions),
        ),
        const SizedBox(height: 14),
      ],
      StatSection(
        title: 'Classes',
        subtitle: 'Most booked first',
        child: GroupBars(
          groups: groupSessions(sessions, (s) => s.classId,
              (s) => s.time.isEmpty ? s.className : '${s.className} · ${s.time}'),
        ),
      ),
      const SizedBox(height: 14),
      StatSection(title: 'Days', child: GroupBars(groups: byWeekday)),
      const SizedBox(height: 14),
      StatSection(
        title: 'Time slots',
        child: GroupBars(
          groups: groupSessions(sessions, (s) => s.time,
              (s) => s.time.isEmpty ? 'No time' : s.time)
            ..sort((a, b) => _minutes(a.key).compareTo(_minutes(b.key))),
        ),
      ),
      const SizedBox(height: 14),
      StatSection(
        title: 'Recent sessions',
        child: sessions.isEmpty
            ? const EmptyStats()
            : Column(
                children: [
                  for (final s in sessions.take(20)) SessionRow(session: s),
                ],
              ),
      ),
    ];
  }

  static int _minutes(String time) {
    final t = parseTimeString(time);
    return t == null ? 24 * 60 : t.hour * 60 + t.minute;
  }
}

/// One session: when, what, and how full / who came.
class SessionRow extends StatelessWidget {
  final SessionStat session;
  final bool showCoach;
  const SessionRow({super.key, required this.session, this.showCoach = false});

  @override
  Widget build(BuildContext context) {
    final s = session;
    final seats = s.capacity > 0 ? '${s.booked}/${s.capacity}' : '${s.booked}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(shortDateLabel(s.date),
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.className,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary)),
                Text(
                    [
                      s.time,
                      if (showCoach && s.coach.isNotEmpty) s.coach,
                    ].where((e) => e.isNotEmpty).join(' · '),
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$seats booked',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary)),
              Text(
                  s.unmarked == s.booked && s.booked > 0
                      ? 'not marked'
                      : '${s.attended} came · ${s.noShow} no-show',
                  style: TextStyle(
                      fontSize: 11,
                      color: s.unmarked == s.booked && s.booked > 0
                          ? AppColors.warning
                          : AppColors.textSecondary)),
            ],
          ),
        ],
      ),
    );
  }
}
