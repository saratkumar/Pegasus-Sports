// Read-side models for the participation stats kept by the
// onBookingWrittenStats Cloud Function (functions/stats.js). The app never
// writes these collections.

int _int(Object? v) => v is num ? v.toInt() : 0;

/// One class session (statsSessions/{date}_{classId}).
class SessionStat {
  final String id;
  final String date; // YYYY-MM-DD
  final String month; // YYYY-MM
  final String classId;
  final String className;
  final String time;
  final String coach;
  final int capacity;
  final int booked;
  final int attended;
  final int noShow;
  final int cancelled;
  final int coachCancelled;
  final int credits;
  final int guests;
  final int juniors;

  const SessionStat({
    required this.id,
    required this.date,
    required this.month,
    required this.classId,
    required this.className,
    required this.time,
    required this.coach,
    required this.capacity,
    required this.booked,
    required this.attended,
    required this.noShow,
    required this.cancelled,
    required this.coachCancelled,
    required this.credits,
    required this.guests,
    required this.juniors,
  });

  factory SessionStat.fromMap(String id, Map<String, dynamic> d) => SessionStat(
        id: id,
        date: (d['date'] ?? '').toString(),
        month: (d['month'] ?? '').toString(),
        classId: (d['classId'] ?? '').toString(),
        className: (d['className'] ?? '').toString(),
        time: (d['time'] ?? '').toString(),
        coach: (d['coach'] ?? '').toString(),
        capacity: _int(d['capacity']),
        booked: _int(d['booked']),
        attended: _int(d['attended']),
        noShow: _int(d['noShow']),
        cancelled: _int(d['cancelled']),
        coachCancelled: _int(d['coachCancelled']),
        credits: _int(d['credits']),
        guests: _int(d['guests']),
        juniors: _int(d['juniors']),
      );

  DateTime get day => DateTime.parse(date);

  /// Booked but not yet marked attended / no-show by the coach.
  int get unmarked => (booked - attended - noShow).clamp(0, booked);
}

/// One account holder's month (statsUserMonths/{uid}_{month}).
class UserMonthStat {
  final String uid;
  final String month;
  final int booked;
  final int attended;
  final int noShow;
  final int cancelled;
  final int credits;

  /// classId → bookings that month.
  final Map<String, int> bookedByClass;
  final Map<String, String> classNames;

  const UserMonthStat({
    required this.uid,
    required this.month,
    required this.booked,
    required this.attended,
    required this.noShow,
    required this.cancelled,
    required this.credits,
    required this.bookedByClass,
    required this.classNames,
  });

  factory UserMonthStat.fromMap(Map<String, dynamic> d) {
    final rawClasses = d['classes'];
    final byClass = <String, int>{};
    if (rawClasses is Map) {
      rawClasses.forEach((k, v) {
        if (v is Map) byClass[k.toString()] = _int(v['booked']);
      });
    }
    final rawNames = d['classNames'];
    return UserMonthStat(
      uid: (d['uid'] ?? '').toString(),
      month: (d['month'] ?? '').toString(),
      booked: _int(d['booked']),
      attended: _int(d['attended']),
      noShow: _int(d['noShow']),
      cancelled: _int(d['cancelled']),
      credits: _int(d['credits']),
      bookedByClass: byClass,
      classNames: rawNames is Map
          ? rawNames.map((k, v) => MapEntry(k.toString(), v.toString()))
          : const {},
    );
  }
}

/// All-time totals for one account holder (statsUsers/{uid}).
class UserStat {
  final String uid;
  final int booked;
  final int attended;
  final int noShow;
  final int cancelled;
  final String? lastSessionDate; // YYYY-MM-DD

  const UserStat({
    required this.uid,
    required this.booked,
    required this.attended,
    required this.noShow,
    required this.cancelled,
    required this.lastSessionDate,
  });

  factory UserStat.fromMap(String uid, Map<String, dynamic> d) => UserStat(
        uid: uid,
        booked: _int(d['booked']),
        attended: _int(d['attended']),
        noShow: _int(d['noShow']),
        cancelled: _int(d['cancelled']),
        lastSessionDate: d['lastSessionDate'] as String?,
      );
}

/// Totals over any set of sessions.
class StatTotals {
  int sessions = 0;
  int booked = 0;
  int attended = 0;
  int noShow = 0;
  int cancelled = 0;
  int coachCancelled = 0;
  int credits = 0;
  int guests = 0;
  int juniors = 0;

  /// Seats offered and seats booked, counting only sessions with a known
  /// capacity — so fill rate isn't skewed by classes without a group size.
  int seats = 0;
  int seatsBooked = 0;

  StatTotals();

  factory StatTotals.of(Iterable<SessionStat> sessions) {
    final t = StatTotals();
    for (final s in sessions) {
      t.add(s);
    }
    return t;
  }

  void add(SessionStat s) {
    if (s.booked > 0) sessions++;
    booked += s.booked;
    attended += s.attended;
    noShow += s.noShow;
    cancelled += s.cancelled;
    coachCancelled += s.coachCancelled;
    credits += s.credits;
    guests += s.guests;
    juniors += s.juniors;
    if (s.capacity > 0 && s.booked > 0) {
      seats += s.capacity;
      seatsBooked += s.booked;
    }
  }

  /// Of the bookings the coach marked, how many turned up. Null when
  /// nothing was marked.
  double? get attendanceRate {
    final marked = attended + noShow;
    return marked == 0 ? null : attended / marked;
  }

  double? get fillRate => seats == 0 ? null : seatsBooked / seats;

  double? get avgPerSession => sessions == 0 ? null : booked / sessions;

  int get unmarked => (booked - attended - noShow).clamp(0, booked);
}
