import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../services/user_service.dart';
import '../../utils/app_colors.dart';
import '../../utils/time_utils.dart';
import '../stats_models.dart';
import '../stats_period.dart';
import '../stats_service.dart';
import '../widgets/stat_widgets.dart';
import 'coach_stats_screen.dart';

/// Business-wide participation: overview, coaches, classes and members.
class AdminStatsScreen extends StatefulWidget {
  const AdminStatsScreen({super.key});

  @override
  State<AdminStatsScreen> createState() => _AdminStatsScreenState();
}

class _AdminData {
  final List<SessionStat> sessions;
  final List<UserMonthStat> userMonths;
  final List<UserStat> users;
  final Map<String, UserModel> profiles;
  _AdminData(this.sessions, this.userMonths, this.users, this.profiles);
}

class _AdminStatsScreenState extends State<AdminStatsScreen> {
  StatsPeriod _period = StatsPeriod.thisMonth;
  late Future<_AdminData> _future = _load();

  Future<_AdminData> _load() async {
    final r = await Future.wait([
      StatsService.sessions(_period),
      StatsService.userMonths(_period),
      StatsService.users(),
      UserService.getAllUsers(),
    ]);
    return _AdminData(
      r[0] as List<SessionStat>,
      r[1] as List<UserMonthStat>,
      r[2] as List<UserStat>,
      {for (final u in r[3] as List<UserModel>) u.uid: u},
    );
  }

  void _setPeriod(StatsPeriod p) => setState(() {
        _period = p;
        _future = _load();
      });

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Statistics'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.primary,
            indicatorColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Coaches'),
              Tab(text: 'Classes'),
              Tab(text: 'Members'),
            ],
          ),
        ),
        body: FutureBuilder<_AdminData>(
          future: _future,
          builder: (context, snap) {
            Widget page(List<Widget> Function(_AdminData) build) =>
                RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () async {
                    setState(() => _future = _load());
                    await _future;
                  },
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      PeriodPicker(value: _period, onChanged: _setPeriod),
                      const SizedBox(height: 8),
                      const StatsFootnote(),
                      const SizedBox(height: 14),
                      if (snap.connectionState != ConnectionState.done)
                        const Padding(
                          padding: EdgeInsets.only(top: 60),
                          child: Center(
                              child: CircularProgressIndicator(
                                  color: AppColors.primary)),
                        )
                      else if (snap.hasError)
                        EmptyStats(
                            message: 'Could not load stats: ${snap.error}')
                      else
                        ...build(snap.data!),
                    ],
                  ),
                );
            return TabBarView(children: [
              page(_overview),
              page(_coaches),
              page(_classes),
              page(_members),
            ]);
          },
        ),
      ),
    );
  }

  // ── Overview ───────────────────────────────────────────────────────────────

  List<Widget> _overview(_AdminData d) {
    final totals = StatTotals.of(d.sessions);
    final months = _period.months();
    final active = _perMember(d).values.where((m) => m.booked > 0).length;
    return [
      StatGrid(tiles: [
        ...totalsTiles(totals),
        StatTile(
            label: 'Active members',
            value: '$active',
            hint: 'booked at least once'),
        StatTile(
            label: 'Guests · Juniors',
            value: '${totals.guests} · ${totals.juniors}',
            hint: 'bookings for them'),
      ]),
      const SizedBox(height: 14),
      if (months.length > 1) ...[
        StatSection(
          title: 'Bookings by month',
          child: MonthlyTrend(months: months, sessions: d.sessions),
        ),
        const SizedBox(height: 14),
      ],
      StatSection(
        title: 'Busiest days',
        child: GroupBars(
          groups: groupSessions(d.sessions, (s) => '${s.day.weekday}',
              (s) => weekdayNames[s.day.weekday - 1])
            ..sort((a, b) => a.key.compareTo(b.key)),
        ),
      ),
      const SizedBox(height: 14),
      StatSection(
        title: 'Busiest times',
        child: GroupBars(
          groups: groupSessions(d.sessions, (s) => s.time,
              (s) => s.time.isEmpty ? 'No time' : s.time)
            ..sort((a, b) => _minutes(a.key).compareTo(_minutes(b.key))),
        ),
      ),
    ];
  }

  // ── Coaches ────────────────────────────────────────────────────────────────

  List<Widget> _coaches(_AdminData d) {
    final groups = groupSessions(d.sessions, (s) => coachKeyOf(s.coach),
        (s) => s.coach.trim().isEmpty ? 'No coach set' : s.coach.trim());
    return [
      StatSection(
        title: 'Coaches',
        subtitle: 'Sessions are counted for the coach who ran them. '
            'Tap a coach for details.',
        child: GroupBars(
          groups: groups,
          onTap: (g) {
            if (g.key == 'unassigned') return;
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => CoachStatsScreen(
                          coachName: g.label,
                          standalone: true,
                          initialPeriod: _period,
                        )));
          },
        ),
      ),
      const SizedBox(height: 14),
      StatSection(
        title: 'Sessions per coach',
        child: groups.isEmpty
            ? const EmptyStats()
            : Column(children: [
                for (final g in groups)
                  _kvRow(g.label,
                      '${g.totals.sessions} sessions · ${g.totals.unmarked} not marked'),
              ]),
      ),
    ];
  }

  // ── Classes ────────────────────────────────────────────────────────────────

  List<Widget> _classes(_AdminData d) {
    final byClass = groupSessions(d.sessions, (s) => s.classId,
        (s) => s.time.isEmpty ? s.className : '${s.className} · ${s.time}');
    final byName = groupSessions(
        d.sessions, (s) => s.className.toLowerCase(), (s) => s.className);
    final lowFill = byClass
        .where((g) => g.totals.fillRate != null && g.totals.sessions >= 2)
        .toList()
      ..sort((a, b) => a.totals.fillRate!.compareTo(b.totals.fillRate!));
    return [
      StatSection(
        title: 'Classes',
        subtitle: 'All time slots of a class together',
        child: GroupBars(groups: byName),
      ),
      const SizedBox(height: 14),
      StatSection(
        title: 'Each time slot',
        child: GroupBars(groups: byClass),
      ),
      const SizedBox(height: 14),
      StatSection(
        title: 'Emptiest time slots',
        subtitle: 'Lowest fill rate, at least 2 sessions',
        child: lowFill.isEmpty
            ? const EmptyStats(message: 'Not enough sessions yet.')
            : Column(children: [
                for (final g in lowFill.take(8))
                  _kvRow(g.label,
                      '${pct(g.totals.fillRate)} full · ${g.totals.sessions} sessions'),
              ]),
      ),
    ];
  }

  // ── Members ────────────────────────────────────────────────────────────────

  /// Each member's totals summed over the period's months.
  Map<String, UserMonthStat> _perMember(_AdminData d) {
    final out = <String, UserMonthStat>{};
    for (final m in d.userMonths) {
      final prev = out[m.uid];
      out[m.uid] = prev == null
          ? m
          : UserMonthStat(
              uid: m.uid,
              month: m.month,
              booked: prev.booked + m.booked,
              attended: prev.attended + m.attended,
              noShow: prev.noShow + m.noShow,
              cancelled: prev.cancelled + m.cancelled,
              credits: prev.credits + m.credits,
              bookedByClass: const {},
              classNames: const {},
            );
    }
    return out;
  }

  String _name(_AdminData d, String uid) {
    final u = d.profiles[uid];
    if (u == null) return 'Removed member';
    return u.name.trim().isNotEmpty ? u.name : u.email;
  }

  List<Widget> _members(_AdminData d) {
    final members = _perMember(d).values.where((m) => m.booked > 0).toList()
      ..sort((a, b) => b.booked.compareTo(a.booked));
    final totalBooked = members.fold<int>(0, (a, m) => a + m.booked);

    final cutoff = dateKey(DateTime.now().subtract(const Duration(days: 30)));
    final quiet = d.users.where((u) {
      final p = d.profiles[u.uid];
      if (p == null || !p.isActive || p.role != 'client') return false;
      final last = u.lastSessionDate;
      return last != null && last.compareTo(cutoff) < 0;
    }).toList()
      ..sort((a, b) => a.lastSessionDate!.compareTo(b.lastSessionDate!));

    final noShows = members.where((m) => m.noShow > 0).toList()
      ..sort((a, b) => b.noShow.compareTo(a.noShow));

    return [
      StatGrid(tiles: [
        StatTile(label: 'Active members', value: '${members.length}'),
        StatTile(
            label: 'Classes per member',
            value: members.isEmpty
                ? '—'
                : (totalBooked / members.length).toStringAsFixed(1),
            hint: 'average, active members'),
      ]),
      const SizedBox(height: 14),
      StatSection(
        title: 'Most active',
        child: members.isEmpty
            ? const EmptyStats(message: 'No bookings in this period yet.')
            : Column(children: [
                for (final m in members.take(15))
                  _kvRow(_name(d, m.uid),
                      '${m.booked} booked · ${m.attended} came'),
              ]),
      ),
      const SizedBox(height: 14),
      StatSection(
        title: 'Gone quiet',
        subtitle: 'Clients whose last class was over 30 days ago — '
            'worth a check-in. Counting started when stats went live.',
        child: quiet.isEmpty
            ? const EmptyStats(message: 'Nobody yet.')
            : Column(children: [
                for (final u in quiet.take(30))
                  _kvRow(_name(d, u.uid),
                      'last class ${shortDateLabel(u.lastSessionDate!)}'),
              ]),
      ),
      const SizedBox(height: 14),
      StatSection(
        title: 'Most no-shows',
        child: noShows.isEmpty
            ? const EmptyStats(message: 'No no-shows recorded.')
            : Column(children: [
                for (final m in noShows.take(10))
                  _kvRow(_name(d, m.uid),
                      '${m.noShow} no-show of ${m.booked} booked'),
              ]),
      ),
    ];
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  Widget _kvRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary)),
            ),
            const SizedBox(width: 8),
            Text(value,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
          ],
        ),
      );

  static int _minutes(String time) {
    final t = parseTimeString(time);
    return t == null ? 24 * 60 : t.hour * 60 + t.minute;
  }
}
