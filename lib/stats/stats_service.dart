import 'package:cloud_firestore/cloud_firestore.dart';

import 'stats_models.dart';
import 'stats_period.dart';

/// Stable lookup key for a coach name. Must match coachKeyOf() in
/// functions/stats.js, which stamps it on every session.
String coachKeyOf(String name) {
  final k = name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return k.isEmpty ? 'unassigned' : k;
}

/// Reads the participation totals the onBookingWrittenStats Cloud Function
/// keeps (see functions/stats.js for how they're counted).
class StatsService {
  static final _db = FirebaseFirestore.instance;

  /// Sessions in [period] up to and including today — upcoming sessions
  /// are left out so rates only cover classes that have happened.
  /// [coach] limits it to that coach's sessions.
  static Future<List<SessionStat>> sessions(StatsPeriod period,
      {String? coach}) async {
    final today = dateKey(DateTime.now());
    final snaps = await Future.wait(period.months().map((m) {
      Query<Map<String, dynamic>> q =
          _db.collection('statsSessions').where('month', isEqualTo: m);
      if (coach != null) {
        q = q.where('coachKey', isEqualTo: coachKeyOf(coach));
      }
      return q.get();
    }));
    final list = [
      for (final snap in snaps)
        for (final d in snap.docs) SessionStat.fromMap(d.id, d.data()),
    ].where((s) => s.date.compareTo(today) <= 0).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// Every member's totals for each month of [period] (admin only).
  static Future<List<UserMonthStat>> userMonths(StatsPeriod period) async {
    final snaps = await Future.wait(period.months().map((m) => _db
        .collection('statsUserMonths')
        .where('month', isEqualTo: m)
        .get()));
    return [
      for (final snap in snaps)
        for (final d in snap.docs) UserMonthStat.fromMap(d.data()),
    ];
  }

  /// All-time totals for every member (admin only).
  static Future<List<UserStat>> users() async {
    final snap = await _db.collection('statsUsers').get();
    return [for (final d in snap.docs) UserStat.fromMap(d.id, d.data())];
  }
}

/// A labelled group of sessions — one coach, one class, one weekday…
class StatGroup {
  final String key;
  final String label;
  final StatTotals totals = StatTotals();
  StatGroup(this.key, this.label);
}

/// Groups [sessions] by [keyOf], biggest (most bookings) first.
List<StatGroup> groupSessions(
  Iterable<SessionStat> sessions,
  String Function(SessionStat) keyOf,
  String Function(SessionStat) labelOf,
) {
  final groups = <String, StatGroup>{};
  for (final s in sessions) {
    final k = keyOf(s);
    (groups[k] ??= StatGroup(k, labelOf(s))).totals.add(s);
  }
  return groups.values.toList()
    ..sort((a, b) => b.totals.booked.compareTo(a.totals.booked));
}
