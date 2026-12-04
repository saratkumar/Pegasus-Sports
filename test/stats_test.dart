import 'package:fitness_booking/stats/stats_models.dart';
import 'package:fitness_booking/stats/stats_period.dart';
import 'package:fitness_booking/stats/stats_service.dart';
import 'package:flutter_test/flutter_test.dart';

SessionStat session(
        {int capacity = 10,
        int booked = 0,
        int attended = 0,
        int noShow = 0,
        String coach = 'Jane'}) =>
    SessionStat.fromMap('id', {
      'date': '2026-11-02',
      'month': '2026-11',
      'classId': 'c1',
      'className': 'HIIT',
      'coach': coach,
      'capacity': capacity,
      'booked': booked,
      'attended': attended,
      'noShow': noShow,
    });

void main() {
  test('totals: attendance counts only marked bookings, fill needs capacity', () {
    final t = StatTotals.of([
      session(booked: 8, attended: 6, noShow: 2),
      session(booked: 4, attended: 0, noShow: 0), // not marked
      session(capacity: 0, booked: 5), // no group size — excluded from fill
      session(booked: 0), // no bookings — not a session
    ]);
    expect(t.sessions, 3);
    expect(t.booked, 17);
    expect(t.attendanceRate, 6 / 8);
    expect(t.fillRate, 12 / 20);
    expect(t.unmarked, 9);
  });

  test('periods map to month keys', () {
    final now = DateTime(2026, 1, 15);
    expect(StatsPeriod.thisMonth.months(now), ['2026-01']);
    expect(StatsPeriod.lastMonth.months(now), ['2025-12']);
    expect(StatsPeriod.last3Months.months(now), ['2025-11', '2025-12', '2026-01']);
    expect(StatsPeriod.thisYear.months(now), ['2026-01']);
  });

  test('coach key matches the server rule', () {
    expect(coachKeyOf('  Jane   Tan '), 'jane tan');
    expect(coachKeyOf(''), 'unassigned');
  });

  test('grouping sorts by bookings', () {
    final groups = groupSessions([
      session(booked: 2, coach: 'A'),
      session(booked: 5, coach: 'B'),
      session(booked: 1, coach: 'A'),
    ], (s) => s.coach, (s) => s.coach);
    expect(groups.map((g) => g.key), ['B', 'A']);
    expect(groups.last.totals.booked, 3);
  });
}
