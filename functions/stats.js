// ── Participation stats ─────────────────────────────────────────────────────
// Bookings don't last: a client cancelling deletes the booking, and the
// admin "Cleanup" tool (lib/services/cleanup_service.dart) deletes every
// past booking. So stats are never calculated from `bookings` — instead this
// trigger keeps running totals, updated on every booking write, in
// collections that nothing else deletes:
//
//   statsSessions/{YYYY-MM-DD}_{classId}  one class session: coach (frozen
//       once the session is over), capacity, booked, attended, no-show,
//       cancelled… — trainer and admin stats are built from these.
//   statsUserMonths/{uid}_{YYYY-MM}       one account holder's month,
//       with a per-class breakdown.
//   statsUsers/{uid}                      all-time totals + last session
//       date (for "members who have gone quiet").
//   statsEvents/{eventId}                 marks a trigger event as applied,
//       so Firestore's at-least-once delivery can't count anything twice.
//
// Only this server code writes them (see firestore.rules).

const { onDocumentWritten } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");
const { Timestamp, FieldValue } = require("firebase-admin/firestore");

// Bookings are dated in Singapore time (the app writes the device's local
// midnight); Singapore has no daylight saving, so a fixed offset is exact.
const SGT_OFFSET_MS = 8 * 60 * 60 * 1000;

function sgtDateKey(millis) {
  const d = new Date(millis + SGT_OFFSET_MS);
  const mm = String(d.getUTCMonth() + 1).padStart(2, "0");
  const dd = String(d.getUTCDate()).padStart(2, "0");
  return `${d.getUTCFullYear()}-${mm}-${dd}`;
}

// Stable lookup key for a coach name (class docs store the coach as a
// display name). Must match coachKeyOf() in lib/stats/stats_service.dart.
function coachKeyOf(name) {
  const k = String(name || "").trim().toLowerCase().replace(/\s+/g, " ");
  return k || "unassigned";
}

const COUNT_FIELDS = [
  "booked", "attended", "noShow", "cancelled", "coachCancelled",
  "credits", "guests", "juniors",
];

/** What one booking document adds to the totals, or null if it adds nothing. */
function contributionOf(data) {
  if (!data) return null;
  if (data.bookingType && data.bookingType !== "class") return null;
  const bd = data.bookingDate;
  const classId = data.classId;
  const uid = data.userId;
  if (!classId || !uid || !bd || typeof bd.toMillis !== "function") return null;

  const dateKey = sgtDateKey(bd.toMillis());
  const counts = {};
  if (data.status === "cancelled_by_trainer") {
    counts.coachCancelled = 1;
  } else {
    counts.booked = 1;
    counts.credits = Number(data.creditsUsed) || 0;
    if (data.attendance === "attended") counts.attended = 1;
    if (data.attendance === "no_show") counts.noShow = 1;
    const guest = String(data.guestName || "").trim();
    const child = String(data.attendeeName || "").trim();
    if (guest) counts.guests = 1;
    else if (child) counts.juniors = 1;
  }
  return {
    dateKey,
    month: dateKey.slice(0, 7),
    classId: String(classId),
    uid: String(uid),
    className: String(data.displayName || ""),
    time: String(data.bookingTime || ""),
    counts,
  };
}

/**
 * Turns one booking write (before → after) into the changes to apply.
 * [todayKey] decides what a delete means: a session still to come was
 * cancelled by the client, while a past one is the Cleanup tool purging
 * history, which must leave the totals untouched.
 * Returns a list of { contribution, sign } (sign +1 adds, -1 removes).
 */
function changesFor(beforeData, afterData, todayKey) {
  const before = contributionOf(beforeData);
  let after = contributionOf(afterData);

  if (afterData === undefined && before) {
    if (before.dateKey < todayKey) return []; // history purge
    after = before.counts.booked
      ? { ...before, counts: { cancelled: 1 } }
      : before; // deleting a coach-cancelled booking changes nothing
  }

  const changes = [];
  if (before) changes.push({ contribution: before, sign: -1 });
  if (after) changes.push({ contribution: after, sign: 1 });
  return changes;
}

/** Adds [sign] × counts into [acc], keyed by [key]. */
function accumulate(acc, key, counts, sign) {
  const row = acc[key] || (acc[key] = {});
  for (const f of COUNT_FIELDS) {
    if (counts[f]) row[f] = (row[f] || 0) + sign * counts[f];
  }
  return row;
}

function nonZero(row) {
  return COUNT_FIELDS.some((f) => row[f]);
}

function increments(row) {
  const out = {};
  for (const f of COUNT_FIELDS) {
    if (row[f]) out[f] = FieldValue.increment(row[f]);
  }
  return out;
}

function capacityOf(cls, dateKey) {
  const override = cls.sessionSlotOverrides?.[dateKey];
  if (Number.isInteger(override)) return override;
  return parseInt(cls.groupSize, 10) || 0;
}

exports.onBookingWrittenStats = onDocumentWritten("bookings/{bookingId}", async (event) => {
  const beforeData = event.data?.before?.data();
  const afterData = event.data?.after?.data();
  const todayKey = sgtDateKey(Date.now());
  const changes = changesFor(beforeData, afterData, todayKey);
  if (changes.length === 0) return;

  // Net effect per session and per user-month — an edit that only touched
  // fields we don't count nets to zero and writes nothing.
  const sessions = {};
  const userMonths = {};
  const users = {};
  for (const { contribution: c, sign } of changes) {
    const s = accumulate(sessions, `${c.dateKey}_${c.classId.replace(/\//g, "_")}`, c.counts, sign);
    s._meta = c;
    const um = accumulate(userMonths, `${c.uid}_${c.month}`, c.counts, sign);
    um._meta = c;
    um._classes = um._classes || {};
    accumulate(um._classes, c.classId, c.counts, sign);
    const u = accumulate(users, c.uid, c.counts, sign);
    if (sign > 0 && c.counts.booked) {
      u._lastSession = u._lastSession && u._lastSession > c.dateKey ? u._lastSession : c.dateKey;
    }
  }
  const sessionKeys = Object.keys(sessions).filter((k) => nonZero(sessions[k]));
  const userMonthKeys = Object.keys(userMonths).filter((k) => nonZero(userMonths[k]));
  const userKeys = Object.keys(users).filter((k) => nonZero(users[k]) || users[k]._lastSession);
  if (sessionKeys.length === 0 && userMonthKeys.length === 0 && userKeys.length === 0) return;

  const db = admin.firestore();

  // Class docs, for the coach / capacity / name of each session. Read
  // outside the transaction: they only matter for sessions not yet over.
  const classIds = [...new Set(sessionKeys.map((k) => sessions[k]._meta.classId))];
  const classDocs = {};
  await Promise.all(classIds.map(async (id) => {
    try {
      const snap = await db.collection("classes").doc(id).get();
      if (snap.exists) classDocs[id] = snap.data();
    } catch (_) {
      // Fallback (Google Sheet) class ids aren't valid doc paths — use the
      // booking's own name/time with no coach.
    }
  }));

  const markerRef = db.collection("statsEvents").doc(event.id);
  await db.runTransaction(async (tx) => {
    // All reads first (Firestore transaction rule).
    const marker = await tx.get(markerRef);
    if (marker.exists) return; // already applied — redelivered event
    const sessionRefs = sessionKeys.map((k) => db.collection("statsSessions").doc(k));
    const sessionSnaps = await Promise.all(sessionRefs.map((r) => tx.get(r)));
    const userRefs = userKeys.map((uid) => db.collection("statsUsers").doc(uid));
    const userSnaps = await Promise.all(userRefs.map((r) => tx.get(r)));

    tx.set(markerRef, {
      at: Timestamp.now(),
      // For an optional TTL policy on statsEvents — markers are only
      // needed for the few minutes a redelivery could take.
      expireAt: Timestamp.fromMillis(Date.now() + 7 * 24 * 60 * 60 * 1000),
    });

    sessionKeys.forEach((key, i) => {
      const row = sessions[key];
      const c = row._meta;
      const existing = sessionSnaps[i].exists ? sessionSnaps[i].data() : null;
      const doc = {
        month: c.month,
        date: c.dateKey,
        classId: c.classId,
        updatedAt: Timestamp.now(),
        ...increments(row),
      };
      // The coach who ran a session is fixed once it's over; until then
      // follow the class, so a coach change before the day is reflected.
      const cls = classDocs[c.classId];
      if (!existing || c.dateKey >= todayKey) {
        const coach = String(cls?.coach || existing?.coach || "").trim();
        doc.coach = coach;
        doc.coachKey = coachKeyOf(coach);
        doc.className = String(cls?.mode || c.className || existing?.className || "");
        doc.time = String(cls?.startTime || c.time || existing?.time || "");
        if (cls) doc.capacity = capacityOf(cls, c.dateKey);
        else if (!existing) doc.capacity = 0;
        if (cls?.type) doc.classType = String(cls.type);
      }
      tx.set(sessionRefs[i], doc, { merge: true });
    });

    for (const key of userMonthKeys) {
      const row = userMonths[key];
      const c = row._meta;
      const classes = {};
      const classNames = {};
      for (const [classId, cRow] of Object.entries(row._classes)) {
        if (!nonZero(cRow)) continue;
        classes[classId] = increments(cRow);
      }
      if (c.className) classNames[c.classId] = c.className;
      tx.set(db.collection("statsUserMonths").doc(key), {
        uid: c.uid,
        month: c.month,
        updatedAt: Timestamp.now(),
        ...increments(row),
        classes,
        classNames,
      }, { merge: true });
    }

    userKeys.forEach((uid, i) => {
      const row = users[uid];
      const doc = { uid, updatedAt: Timestamp.now(), ...increments(row) };
      // Only ever moves forward: a cancellation leaves the last booked
      // date as it was (a slight overstatement of how recently they were
      // active, never an understatement).
      const stored = userSnaps[i].exists ? userSnaps[i].data().lastSessionDate : null;
      if (row._lastSession && (!stored || row._lastSession > stored)) {
        doc.lastSessionDate = row._lastSession;
      }
      tx.set(userRefs[i], doc, { merge: true });
    });
  });
});

exports._test = { sgtDateKey, coachKeyOf, contributionOf, changesFor };
