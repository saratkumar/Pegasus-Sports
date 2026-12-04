// Run with: npm test (from functions/)
const test = require("node:test");
const assert = require("node:assert/strict");
const { Timestamp } = require("firebase-admin/firestore");
const { sgtDateKey, coachKeyOf, contributionOf, changesFor } = require("../stats")._test;

// Device-local midnight in Singapore = 16:00 UTC the previous day.
const sgMidnight = (y, m, d) => Timestamp.fromMillis(Date.UTC(y, m - 1, d) - 8 * 3600 * 1000);

const booking = (extra = {}) => ({
  userId: "u1",
  classId: "c1",
  displayName: "HIIT",
  bookingType: "class",
  bookingDate: sgMidnight(2026, 12, 3),
  bookingTime: "7:00 AM",
  creditsUsed: 1,
  ...extra,
});

test("dates are read in Singapore time", () => {
  assert.equal(sgtDateKey(sgMidnight(2026, 12, 1).toMillis()), "2026-12-01");
  assert.equal(sgtDateKey(sgMidnight(2027, 1, 1).toMillis()), "2027-01-01");
});

test("coach keys ignore case and spacing", () => {
  assert.equal(coachKeyOf("  Jane   Tan "), "jane tan");
  assert.equal(coachKeyOf(""), "unassigned");
});

test("a booking counts as booked, with attendance and who attends", () => {
  assert.deepEqual(contributionOf(booking()).counts, { booked: 1, credits: 1 });
  assert.deepEqual(contributionOf(booking({ attendance: "attended", guestName: "Ann" })).counts,
    { booked: 1, credits: 1, attended: 1, guests: 1 });
  assert.deepEqual(contributionOf(booking({ attendance: "no_show", attendeeName: "Kid" })).counts,
    { booked: 1, credits: 1, noShow: 1, juniors: 1 });
  assert.deepEqual(contributionOf(booking({ status: "cancelled_by_trainer" })).counts,
    { coachCancelled: 1 });
  assert.equal(contributionOf(booking({ bookingType: "appointment" })), null);
});

test("deleting a future booking is a client cancellation", () => {
  const changes = changesFor(booking(), undefined, "2026-12-01");
  assert.equal(changes.length, 2);
  assert.deepEqual(changes[0], { contribution: contributionOf(booking()), sign: -1 });
  assert.deepEqual(changes[1].contribution.counts, { cancelled: 1 });
});

test("deleting a past booking (Cleanup) leaves totals alone", () => {
  assert.deepEqual(changesFor(booking(), undefined, "2026-12-04"), []);
});

test("marking attendance replaces the old contribution", () => {
  const changes = changesFor(booking(), booking({ attendance: "attended" }), "2026-12-03");
  assert.deepEqual(changes.map((c) => c.sign), [-1, 1]);
  assert.equal(changes[1].contribution.counts.attended, 1);
});
