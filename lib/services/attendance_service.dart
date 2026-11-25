import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'config_service.dart';

/// What the coach recorded for one booking.
enum AttendanceStatus {
  attended('attended', 'Attended'),
  noShow('no_show', 'No-show');

  final String value;
  final String label;
  const AttendanceStatus(this.value, this.label);

  static AttendanceStatus? from(Object? v) {
    for (final s in values) {
      if (s.value == v) return s;
    }
    return null;
  }
}

/// One person booked into a session.
class AttendanceEntry {
  final String bookingId;
  final String userId;
  final String name;

  /// Who this is: a member, a junior (with their parent) or a member's guest.
  final String kind;
  AttendanceStatus? status;
  String markedByName;

  AttendanceEntry({
    required this.bookingId,
    required this.userId,
    required this.name,
    required this.kind,
    required this.status,
    required this.markedByName,
  });
}

/// Coaches (and admins) record who actually came to a session. The result
/// is stored on each booking (`attendance`, plus who marked it and when),
/// and mirrored to the Activity Log as "Attended" / "No-show".
class AttendanceService {
  static final _db = FirebaseFirestore.instance;

  /// Marking opens this long before the session starts (early check-in).
  static const openBefore = Duration(minutes: 15);

  /// Everyone booked into [classId] on [date] (cancelled bookings excluded),
  /// sorted by name.
  static Future<List<AttendanceEntry>> loadSession(
      String classId, DateTime date) async {
    final snap = await _db
        .collection('bookings')
        .where('classId', isEqualTo: classId)
        .get();
    final day = DateTime(date.year, date.month, date.day);
    final docs = snap.docs.where((d) {
      final data = d.data();
      if (data['status'] == 'cancelled_by_trainer') return false;
      final bd = data['bookingDate'];
      if (bd is! Timestamp) return false;
      final dt = bd.toDate();
      return DateTime(dt.year, dt.month, dt.day) == day;
    }).toList();

    // Member names, one read per distinct member.
    final uids = {for (final d in docs) (d.data()['userId'] ?? '').toString()}
      ..remove('');
    final names = <String, String>{};
    await Future.wait(uids.map((uid) async {
      try {
        final u = await _db.collection('users').doc(uid).get();
        final data = u.data();
        final n =
            (data?['name'] ?? data?['displayName'] ?? data?['email'] ?? '')
                .toString()
                .trim();
        names[uid] = n.isEmpty ? 'Member' : n;
      } catch (_) {
        names[uid] = 'Member';
      }
    }));

    final entries = docs.map((d) {
      final data = d.data();
      final uid = (data['userId'] ?? '').toString();
      final member = names[uid] ?? 'Member';
      final guest = (data['guestName'] as String?)?.trim();
      final child = (data['attendeeName'] as String?)?.trim();
      final String name;
      final String kind;
      if (guest != null && guest.isNotEmpty) {
        name = guest;
        kind = 'Guest of $member';
      } else if (child != null && child.isNotEmpty) {
        name = child;
        kind = 'Junior · parent $member';
      } else {
        name = member;
        kind = 'Member';
      }
      return AttendanceEntry(
        bookingId: d.id,
        userId: uid,
        name: name,
        kind: kind,
        status: AttendanceStatus.from(data['attendance']),
        markedByName: (data['attendanceMarkedByName'] ?? '').toString(),
      );
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return entries;
  }

  /// Records [status] for each of [entries] (null clears the mark).
  static Future<void> mark(
    List<AttendanceEntry> entries,
    AttendanceStatus? status, {
    required String classId,
    required String className,
    required DateTime date,
    required String sessionTime,
    required String markedByRole,
  }) async {
    if (entries.isEmpty) return;
    final me = FirebaseAuth.instance.currentUser;
    var myName = me?.displayName ?? '';
    if (me != null) {
      try {
        final doc = await _db.collection('users').doc(me.uid).get();
        final n = (doc.data()?['name'] ?? '').toString().trim();
        if (n.isNotEmpty) myName = n;
      } catch (_) {}
    }
    if (myName.isEmpty) myName = me?.email ?? '';

    final batch = _db.batch();
    for (final e in entries) {
      final ref = _db.collection('bookings').doc(e.bookingId);
      batch.update(
          ref,
          status == null
              ? {
                  'attendance': FieldValue.delete(),
                  'attendanceMarkedBy': FieldValue.delete(),
                  'attendanceMarkedByName': FieldValue.delete(),
                  'attendanceMarkedAt': FieldValue.delete(),
                }
              : {
                  'attendance': status.value,
                  'attendanceMarkedBy': me?.uid,
                  'attendanceMarkedByName': myName,
                  'attendanceMarkedAt': FieldValue.serverTimestamp(),
                });
    }
    await batch.commit();

    for (final e in entries) {
      e.status = status;
      e.markedByName = status == null ? '' : myName;
      if (status == null) continue;
      unawaited(ConfigService.logActivityEvent(
        eventType: status == AttendanceStatus.attended ? 'Attended' : 'No-show',
        classId: classId,
        className: className,
        sessionDate: date,
        sessionTime: sessionTime,
        userId: e.userId,
        userName: e.name,
        bookedByRole: markedByRole,
        creditsUsed: 0,
        bookingId: e.bookingId,
        note: myName.isEmpty ? '' : 'Marked by $myName',
      ));
    }
  }
}
