// Fills the LOCAL Firestore emulator with about four months of made-up
// bookings, so the Statistics screens (admin More → Statistics, trainer
// Stats tab) have something to show. See docs/testing-locally.md.
//
// Everything here goes to the emulator at 127.0.0.1: the target is
// hard-coded, nothing reads or writes production, and the script stops if
// the emulators aren't running.
//
// The bookings are counted by the real onBookingWrittenStats function
// running in the functions emulator, so this also tests the server side.
// The one exception is member cancellations of past sessions (a booking
// can only be cancelled before its class happens, which can't be replayed
// after the fact): those are added straight to the stats totals at the end.
//
// Usage (emulators running, `node tool/emulator_seed.js` done first):
//   node tool/emulator_seed_stats.js
// To start again from nothing, restart the emulators (they keep no data)
// and run both seed scripts again.

const PROJECT = 'fitness-booking-app-23bdc';
const HOST = 'http://127.0.0.1';
const DOCS = `${HOST}:8080/v1/projects/${PROJECT}/databases/(default)/documents`;
const AUTH = { authorization: 'Bearer owner', 'content-type': 'application/json' }; // emulator admin

const WEEKS_BACK = 17; // reaches back into August: covers "Last 3 months"
const DAYS_AHEAD = 7; // a few upcoming bookings (the screens leave them out)
const MAX_CLASSES = 8;
const TRAINER_NAME = 'Test Trainer'; // trainer@test.com from emulator_seed.js

const MEMBER_NAMES = [
  'Aisha Rahman', 'Ben Tan', 'Chloe Lim', 'Daniel Ong', 'Elaine Goh', 'Farhan Ali',
  'Grace Lee', 'Hafiz Ismail', 'Ivy Chua', 'Jason Koh', 'Kavya Nair', 'Lucas Teo',
  'Mei Ling Ho', 'Nathan Yeo', 'Olivia Wong', 'Priya Menon', 'Qi Hui Ng', 'Ryan Sim',
  'Sofia Tay', 'Terence Low', 'Umairah Said', 'Victor Chan', 'Wen Jie Pang', 'Xin Yi Toh',
];
// The last four stop booking six weeks ago, so "Gone quiet" has names.
const QUIET_FROM = MEMBER_NAMES.length - 4;
// This one often doesn't turn up, for "Most no-shows".
const NO_SHOW_MEMBER = 5;
// These two book for a child sometimes ("Juniors").
const PARENTS = { 2: 'Ethan Lim', 9: 'Sophie Koh' };

const DAY_NAMES = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

// Same numbers on every run.
let seed = 20261204;
const rand = () => ((seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648);
const pick = (arr) => arr[Math.floor(rand() * arr.length)];

const SGT_MS = 8 * 3600 * 1000;
const sgtToday = () => {
  const d = new Date(Date.now() + SGT_MS);
  return new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
};
const key = (d) => d.toISOString().slice(0, 10);
// The app stores a booking's date as the device's local midnight (Singapore).
const sgtMidnight = (d) => new Date(d.getTime() - SGT_MS).toISOString();

const str = (s) => ({ stringValue: String(s) });
const int = (n) => ({ integerValue: String(n) });
const ts = (iso) => ({ timestampValue: iso });

async function req(method, url, body) {
  const r = await fetch(url, { method, headers: AUTH, body: body ? JSON.stringify(body) : undefined });
  const t = await r.text();
  if (!r.ok) throw new Error(`${method} ${url.replace(DOCS, '')}: ${r.status} ${t.slice(0, 300)}`);
  return t ? JSON.parse(t) : {};
}

async function list(collection) {
  const out = [];
  let page = '';
  do {
    const j = await req('GET', `${DOCS}/${collection}?pageSize=300${page ? `&pageToken=${page}` : ''}`);
    out.push(...(j.documents || []));
    page = j.nextPageToken;
  } while (page);
  return out;
}

const plain = (f = {}) => Object.fromEntries(Object.entries(f).map(([k, v]) => [k,
  v.stringValue ?? (v.integerValue != null ? Number(v.integerValue) : v.doubleValue ?? v.booleanValue ?? null)]));

async function commit(writes) {
  for (let i = 0; i < writes.length; i += 400) {
    await req('POST', `${DOCS}:commit`, { writes: writes.slice(i, i + 400) });
  }
}
const setDoc = (path, fields) => ({ update: { name: `projects/${PROJECT}/databases/(default)/documents/${path}`, fields } });

async function up(port) {
  try { await fetch(`${HOST}:${port}/`); return true; } catch { return false; }
}

(async () => {
  if (!(await up(8080))) {
    console.error('The Firestore emulator is not running on 127.0.0.1:8080. Start the emulators first:\n' +
      '  firebase emulators:start --only auth,firestore,functions --project ' + PROJECT);
    process.exit(1);
  }
  if (!(await up(5001))) {
    console.error('The functions emulator is not running (port 5001). The stats are counted by the\n' +
      'onBookingWrittenStats function, so start all three:  --only auth,firestore,functions');
    process.exit(1);
  }

  const existing = await req('GET', `${DOCS}/users/stats-member-01`).catch(() => null);
  if (existing?.name) {
    console.error('Mock stats data is already in the emulator. To start again, restart the emulators\n' +
      'and run node tool/emulator_seed.js, then this script.');
    process.exit(1);
  }

  // Weekly classes copied by emulator_seed.js, a spread of days and times.
  const classes = (await list('classes'))
    .map((d) => ({ id: d.name.split('/').pop(), ...plain(d.fields) }))
    .filter((c) => c.isActive !== false && (c.occurrence || 'weekly') === 'weekly' &&
      DAY_NAMES.includes(c.day) && c.startTime);
  if (classes.length === 0) {
    console.error('No classes in the emulator. Run node tool/emulator_seed.js first.');
    process.exit(1);
  }
  classes.sort((a, b) => DAY_NAMES.indexOf(a.day) - DAY_NAMES.indexOf(b.day) || a.startTime.localeCompare(b.startTime));
  const step = Math.max(1, Math.floor(classes.length / MAX_CLASSES));
  const chosen = classes.filter((_, i) => i % step === 0).slice(0, MAX_CLASSES);

  // trainer@test.com coaches the first two (in the emulator only), so the
  // trainer Stats tab has sessions when signed in as them.
  const writes = [];
  chosen.forEach((c, i) => {
    if (i < 2) c.coach = TRAINER_NAME;
    c.capacity = parseInt(c.groupSize, 10) || 0;
    c.popularity = 0.35 + rand() * 0.55; // how full it usually is
  });
  for (const c of chosen.slice(0, 2)) {
    writes.push({ ...setDoc(`classes/${c.id}`, { coach: str(TRAINER_NAME) }), updateMask: { fieldPaths: ['coach'] } });
  }
  await commit(writes.splice(0));

  // Members (no sign-in accounts; they only need to exist for names).
  const members = MEMBER_NAMES.map((name, i) => ({ uid: `stats-member-${String(i + 1).padStart(2, '0')}`, name, i }));
  for (const m of members) {
    writes.push(setDoc(`users/${m.uid}`, {
      name: str(m.name),
      email: str(`${m.name.toLowerCase().replace(/\s+/g, '.')}@stats.test`),
      phone: str(''),
      role: str('client'),
      isActive: { booleanValue: true },
      credits: int(0),
      memberships: { arrayValue: {} },
      adminPermissions: { arrayValue: {} },
      mockStats: { booleanValue: true },
    }));
  }
  await commit(writes.splice(0));

  // Bookings, one class session at a time.
  const today = sgtToday();
  const todayKey = key(today);
  const quietCutoff = new Date(today.getTime() - 42 * 86400000);
  const recentUnmarked = new Date(today.getTime() - 2 * 86400000);
  const start = new Date(today.getTime() - WEEKS_BACK * 7 * 86400000);
  const end = new Date(today.getTime() + DAYS_AHEAD * 86400000);
  let n = 0;
  let expectedBooked = 0;
  let coachCancelledDone = false;
  const pastSessions = []; // for the cancellation pass

  for (let d = new Date(start); d <= end; d = new Date(d.getTime() + 86400000)) {
    const weekday = DAY_NAMES[(d.getUTCDay() + 6) % 7];
    const dk = key(d);
    for (const c of chosen.filter((x) => x.day === weekday)) {
      const seats = c.capacity || 10;
      const want = Math.max(1, Math.min(seats, Math.round(seats * c.popularity * (0.7 + rand() * 0.6))));
      const pool = members.filter((m) => m.i < QUIET_FROM || d < quietCutoff);
      const attendees = [...pool].sort(() => rand() - 0.5).slice(0, want);
      const past = dk < todayKey;
      // One past session called off by the coach.
      const coachCancelled = past && !coachCancelledDone && dk > key(new Date(today.getTime() - 30 * 86400000)) && rand() < 0.3;
      if (coachCancelled) coachCancelledDone = true;
      if (past && !coachCancelled) pastSessions.push({ dk, c, attendees });
      // Recent sessions are sometimes not marked yet ("Not marked").
      const marked = past && !(d >= recentUnmarked && rand() < 0.6) && rand() < 0.93;

      for (const m of attendees) {
        const f = {
          userId: str(m.uid),
          classId: str(c.id),
          displayName: str(c.mode || ''),
          bookingType: str('class'),
          bookingDay: str(weekday),
          bookingDate: ts(sgtMidnight(d)),
          bookingTime: str(c.startTime),
          createdAt: ts(new Date(d.getTime() - 3 * 86400000).toISOString()),
          bookedBy: str(m.uid),
          bookedByRole: str('client'),
          creditsUsed: int(1),
          mockStats: { booleanValue: true },
        };
        if (PARENTS[m.i] && rand() < 0.35) {
          f.attendeeName = str(PARENTS[m.i]);
          f.attendeeId = str(`mock-child-${m.i}`);
        } else if (rand() < 0.04) {
          f.guestName = str(pick(['Alex (guest)', 'Sam (guest)', 'Jo (guest)']));
        }
        if (coachCancelled) f.status = str('cancelled_by_trainer');
        else expectedBooked++;
        if (marked && !coachCancelled) {
          const noShowChance = m.i === NO_SHOW_MEMBER ? 0.45 : 0.08;
          f.attendance = str(rand() < noShowChance ? 'no_show' : 'attended');
        }
        writes.push(setDoc(`bookings/mock-${dk}-${c.id}-${m.uid}`, f));
        n++;
      }
    }
  }
  console.log(`Writing ${n} bookings for ${chosen.length} time slots, ${key(start)} to ${key(end)}…`);
  await commit(writes.splice(0));

  // Wait for the function to count them all.
  process.stdout.write('Waiting for onBookingWrittenStats to count them');
  const deadline = Date.now() + 10 * 60 * 1000;
  let counted = 0;
  while (Date.now() < deadline) {
    const sessions = await list('statsSessions');
    counted = sessions.reduce((a, s) => a + (Number(s.fields?.booked?.integerValue) || 0), 0);
    if (counted >= expectedBooked) break;
    process.stdout.write('.');
    await new Promise((r) => setTimeout(r, 3000));
  }
  console.log(` ${counted}/${expectedBooked}`);
  if (counted < expectedBooked) {
    console.error('Not everything was counted in time. Check the emulator terminal for function errors.');
    process.exit(1);
  }
  if (counted > expectedBooked) {
    console.error(`Counted more than written (${counted} > ${expectedBooked}): something counted twice.`);
    process.exit(1);
  }

  // Member cancellations of past sessions, added straight to the totals.
  let cancels = 0;
  const inc = {};
  const bump = (path, extra) => { (inc[path] ||= { n: 0, extra }).n++; };
  for (const s of pastSessions) {
    if (rand() > 0.2) continue;
    const who = pick(members.filter((m) => !s.attendees.includes(m)));
    const sessionId = `${s.dk}_${s.c.id.replace(/\//g, '_')}`;
    bump(`statsSessions/${sessionId}`);
    bump(`statsUserMonths/${who.uid}_${s.dk.slice(0, 7)}`, { uid: who.uid, month: s.dk.slice(0, 7) });
    bump(`statsUsers/${who.uid}`, { uid: who.uid });
    cancels++;
  }
  for (const [path, { n: k, extra = {} }] of Object.entries(inc)) {
    // Merge: set uid/month (for a member with no bookings that month yet)
    // and add to `cancelled`, leaving every other field as it is.
    const fields = Object.fromEntries(Object.entries(extra).map(([f, v]) => [f, str(v)]));
    writes.push({
      ...setDoc(path, fields),
      updateMask: { fieldPaths: Object.keys(fields) },
      updateTransforms: [{ fieldPath: 'cancelled', increment: int(k) }],
    });
  }
  await commit(writes.splice(0));
  console.log(`Added ${cancels} member cancellations to past sessions.`);

  console.log('\nDone: all of it is in the local emulator only.');
  console.log('See it in the app (test mode):');
  console.log('  admin@test.com    More → Statistics (Overview, Coaches, Classes, Members)');
  console.log(`  trainer@test.com  Stats tab (coaches ${chosen.slice(0, 2).map((c) => `${c.mode} ${c.day} ${c.startTime}`).join(' and ')})`);
  console.log('Raw totals: http://localhost:4000/firestore (statsSessions, statsUserMonths, statsUsers).');
})().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
