// Tests for optional In-Game Events & World Bosses alerts:
//   - deterministic schedule math for NA & EU (RU) + US Eastern DST transitions
//   - POST /event-prefs validation, canonicalization, no-op on unchanged payload
//   - /sync and /schedule ignore evt: IDs
//   - cron dispatch via sendDueEvents + deduplication via event_sent
//   - cascade delete on /unsubscribe + 3-day idle retention fix (40-day max preserved)
import test, { before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import fs from 'node:fs';
import nodeCrypto from 'node:crypto';
import { getPlatformProxy } from 'wrangler';
import worker, { sendDueEvents, pruneSubscriptions, AlertScheduler } from '../src/index.js';
import { CORE_EVENTS, serverWallToUtcMs, occurrencesInWindow, dueEventAlerts, validateEventPrefs, eventAlertTitle, eventAlertBody, nextEventAlertMs, oneTimeTargetMs } from '../src/events.js';

const MOCK = 9924;
let proxy;
let env;
let queries;
let pushes;
let mock;

function countingDb(db) {
  return {
    prepare(sql) {
      const stmt = db.prepare(sql);
      const wrap = (s) => ({
        bind: (...a) => wrap(s.bind(...a)),
        first: (...a) => { queries++; return s.first(...a); },
        run: (...a) => { queries++; return s.run(...a); },
        all: (...a) => { queries++; return s.all(...a); },
        raw: s,
      });
      return wrap(stmt);
    },
    batch(stmts) { queries += stmts.length; return db.batch(stmts.map((s) => s.raw)); },
    exec: (sql) => db.exec(sql),
  };
}

const sqlStatements = (text) => text.split('\n').map((l) => l.replace(/--.*$/, '')).join(' ')
  .split(';').map((x) => x.trim()).filter(Boolean);

function migrationStatements() {
  const dir = new URL('../migrations/', import.meta.url);
  return fs.readdirSync(dir).filter((f) => f.endsWith('.sql')).sort()
    .flatMap((f) => sqlStatements(fs.readFileSync(new URL(f, dir), 'utf8')));
}

before(async () => {
  proxy = await getPlatformProxy({ persist: false });
  const schema = sqlStatements(fs.readFileSync(new URL('../schema.sql', import.meta.url), 'utf8'));
  for (const s of schema) await proxy.env.DB.prepare(s).run();
  for (const s of migrationStatements()) await proxy.env.DB.prepare(s).run();
  const pair = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const pub = Buffer.from(await crypto.subtle.exportKey('raw', pair.publicKey)).toString('base64url');
  env = {
    DB: countingDb(proxy.env.DB),
    VAPID_PUBLIC_KEY: pub,
    VAPID_PRIVATE_JWK: JSON.stringify(await crypto.subtle.exportKey('jwk', pair.privateKey)),
    EXTRA_PUSH_HOSTS: `127.0.0.1:${MOCK}`,
    ALLOWED_ORIGINS: 'https://artimer.win',
    APP_URL: 'https://artimer.win/',
  };
  mock = http.createServer((req, res) => {
    req.resume();
    req.on('end', () => {
      pushes.push(req.url);
      res.writeHead(req.url.endsWith('/gone') ? 410 : 201);
      res.end();
    });
  });
  await new Promise((r) => mock.listen(MOCK, '127.0.0.1', r));
});

after(async () => {
  await new Promise((r) => mock.close(r));
  await proxy.dispose();
});

beforeEach(async () => {
  await proxy.env.DB.batch([
    proxy.env.DB.prepare('DELETE FROM alerts'),
    proxy.env.DB.prepare('DELETE FROM event_prefs'),
    proxy.env.DB.prepare('DELETE FROM event_sent'),
    proxy.env.DB.prepare('DELETE FROM subscriptions'),
  ]);
  queries = 0;
  pushes = [];
});

async function post(path, body, origin = 'https://artimer.win') {
  const req = new Request(`https://push.test${path}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Origin: origin },
    body: JSON.stringify(body),
  });
  const res = await worker.fetch(req, env);
  return { status: res.status, body: await res.json() };
}

async function subscribe(tag = 'u1') {
  const ecdh = nodeCrypto.createECDH('prime256v1');
  ecdh.generateKeys();
  const r = await post('/subscribe', {
    subscription: {
      endpoint: `http://127.0.0.1:${MOCK}/${tag}`,
      keys: {
        p256dh: ecdh.getPublicKey().toString('base64url'),
        auth: nodeCrypto.randomBytes(16).toString('base64url'),
      },
    },
  });
  assert.equal(r.status, 200);
  return r.body.subscriptionId;
}

test('core list has the approved events including Golden Plains Battle', () => {
  assert.equal(CORE_EVENTS.length, 12);
  assert.deepEqual(
    CORE_EVENTS.map((e) => e.id),
    ['daily_reset', 'cr_ynystere', 'cr_auroria', 'gr', 'abyssal', 'lusca', 'golden_plains', 'kraken', 'black_dragon', 'leviathan', 'charybdis', 'red_dragon'],
  );
});

test('NA EST/EDT DST transitions and EU (RU) UTC+3 wall-clock math', () => {
  // Winter (EST, UTC-5): Dec 26, 2026 18:30 EST -> 23:30 UTC (Kraken Sat)
  assert.equal(serverWallToUtcMs('na', 2026, 12, 26, 18, 30), Date.UTC(2026, 11, 26, 23, 30));
  // Summer (EDT, UTC-4): Jul 4, 2026 18:30 EDT -> 22:30 UTC
  assert.equal(serverWallToUtcMs('na', 2026, 7, 4, 18, 30), Date.UTC(2026, 6, 4, 22, 30));
  // Spring-forward Sunday (Mar 14, 2027): 02:21 skipped hour resolves to 07:21 UTC (03:21 EDT)
  assert.equal(serverWallToUtcMs('na', 2027, 3, 14, 2, 21), Date.UTC(2027, 2, 14, 7, 21));
  // Fall-back Sunday (Nov 7, 2027): 01:20 EDT -> 05:20 UTC, 02:21 EST -> 07:21 UTC
  assert.equal(serverWallToUtcMs('na', 2027, 11, 7, 1, 20), Date.UTC(2027, 10, 7, 5, 20));
  assert.equal(serverWallToUtcMs('na', 2027, 11, 7, 2, 21), Date.UTC(2027, 10, 7, 7, 21));
  // RU (Europe/Moscow, UTC+3 year-round): Dec 26, 2026 19:30 MSK -> 16:30 UTC (Kraken Sat RU)
  assert.equal(serverWallToUtcMs('ru', 2026, 12, 26, 19, 30), Date.UTC(2026, 11, 26, 16, 30));
  assert.equal(serverWallToUtcMs('ru', 2026, 7, 4, 19, 30), Date.UTC(2026, 6, 4, 16, 30));
});

test('NA & RU schedules match verified wiki times (4h IG rifts + fixed bosses)', () => {
  // Dec 26, 2026 is Saturday. NA CR Ynystere: 00:20, 04:20, 08:20, 12:20, 16:20, 20:20 EST
  const crNa = occurrencesInWindow('cr_ynystere', 'na', Date.UTC(2026, 11, 26, 5, 0), Date.UTC(2026, 11, 27, 4, 59));
  assert.equal(crNa.length, 6);
  assert.equal(crNa[0], Date.UTC(2026, 11, 26, 5, 20)); // 00:20 EST
  assert.equal(crNa[1] - crNa[0], 4 * 3600 * 1000);

  // NA Kraken on Sat Dec 26: 18:30 EST = 23:30 UTC; RU Kraken on Sat Dec 26: 19:30 MSK = 16:30 UTC
  const krakenNa = occurrencesInWindow('kraken', 'na', Date.UTC(2026, 11, 26, 0, 0), Date.UTC(2026, 11, 27, 0, 0));
  assert.deepEqual(krakenNa, [Date.UTC(2026, 11, 26, 23, 30)]);
  const krakenRu = occurrencesInWindow('kraken', 'ru', Date.UTC(2026, 11, 26, 0, 0), Date.UTC(2026, 11, 27, 0, 0));
  assert.deepEqual(krakenRu, [Date.UTC(2026, 11, 26, 16, 30)]);
});

test('POST /event-prefs validates payload and no-ops on unchanged writes', async () => {
  const subId = await subscribe('prefs');

  // Rejects unknown event ID
  let r = await post('/event-prefs', { subscriptionId: subId, enabled: true, server: 'na', events: ['delphinad'], leads: [15] });
  assert.equal(r.status, 400);

  // Rejects invalid server
  r = await post('/event-prefs', { subscriptionId: subId, enabled: true, server: 'eu', events: ['kraken'], leads: [15] });
  assert.equal(r.status, 400);

  // Rejects enabling with 0 events
  r = await post('/event-prefs', { subscriptionId: subId, enabled: true, server: 'na', events: [], leads: [15] });
  assert.equal(r.status, 400);

  // Rejects invalid lead time
  r = await post('/event-prefs', { subscriptionId: subId, enabled: true, server: 'na', events: ['kraken'], leads: [7] });
  assert.equal(r.status, 400);

  // Valid save writes once and canonicalizes order
  r = await post('/event-prefs', { subscriptionId: subId, enabled: true, server: 'na', events: ['kraken', 'cr_ynystere'], leads: [30, 15] });
  assert.equal(r.status, 200);
  assert.equal(r.body.changed, true);
  assert.deepEqual(r.body.events, ['cr_ynystere', 'kraken']);
  assert.deepEqual(r.body.leads, [15, 30]);

  // Identical payload (even in different order) is a no-op with 0 write statements
  queries = 0;
  r = await post('/event-prefs', { subscriptionId: subId, enabled: true, server: 'na', events: ['cr_ynystere', 'kraken'], leads: [15, 30] });
  assert.equal(r.status, 200);
  assert.equal(r.body.changed, false);
  assert.equal(queries, 2); // requireSub + SELECT event_prefs only, no batch write!

  // Disabling with 0 events is allowed
  r = await post('/event-prefs', { subscriptionId: subId, enabled: false, server: 'na', events: [], leads: [15] });
  assert.equal(r.status, 200);
  assert.equal(r.body.enabled, false);
});

test('sendDueEvents dispatches due alerts once and deduplicates via event_sent', async () => {
  const subId = await subscribe('evsend');
  const r = await post('/event-prefs', {
    subscriptionId: subId,
    enabled: true,
    server: 'na',
    events: ['kraken'],
    leads: [15],
  });
  assert.equal(r.status, 200);

  // Sat Dec 26, 2026 NA Kraken is 23:30 UTC; 15 min lead fires at 23:15 UTC.
  const fireTime = Date.UTC(2026, 11, 26, 23, 15, 0);
  const s1 = await sendDueEvents(env, fireTime, 'cron');
  assert.equal(s1.due, 1);
  assert.equal(s1.sent, 1);
  assert.equal(pushes.length, 1);

  // Next minute cron tick must NOT re-send the same occurrence+lead
  const s2 = await sendDueEvents(env, fireTime + 60_000, 'cron');
  assert.equal(s2.due, 0);
  assert.equal(s2.sent, 0);
  assert.equal(pushes.length, 1);
});

test('/schedule and /sync ignore evt: IDs and never interfere with event_prefs', async () => {
  const subId = await subscribe('iso');
  await post('/event-prefs', { subscriptionId: subId, enabled: true, server: 'na', events: ['gr'], leads: [15] });

  const future = Date.now() + 3600_000;
  const s = await post('/schedule', {
    subscriptionId: subId,
    alerts: [
      { id: 't1:1', fireAt: future, title: 'Pine ready' },
      { id: 'evt:gr', fireAt: future, title: 'Ignored event id' },
    ],
  });
  assert.equal(s.status, 200);
  assert.equal(s.body.scheduled, 1);

  const sync = await post('/sync', {
    subscriptionId: subId,
    alerts: [{ id: 'evt:kraken', fireAt: future, title: 'Ignored' }],
  });
  assert.equal(sync.status, 200);
  assert.equal(sync.body.scheduled, 0);

  // event_prefs still intact
  const row = await proxy.env.DB.prepare('SELECT enabled, events FROM event_prefs WHERE sub_id = ?').bind(subId).first();
  assert.equal(row.enabled, 1);
  assert.equal(row.events, '["gr"]');
});

test('/unsubscribe cascades event_prefs and event_sent; 3-day idle rule keeps event-only subs alive up to 40 days', async () => {
  const DAY = 24 * 3600 * 1000;
  const subA = await subscribe('evonly');
  const subB = await subscribe('unsub');

  await post('/event-prefs', { subscriptionId: subA, enabled: true, server: 'ru', events: ['lusca'], leads: [10] });
  await post('/event-prefs', { subscriptionId: subB, enabled: true, server: 'na', events: ['lusca'], leads: [10] });

  // Unsubscribe subB cascades delete
  const u = await post('/unsubscribe', { subscriptionId: subB });
  assert.equal(u.status, 200);
  const gonePref = await proxy.env.DB.prepare('SELECT * FROM event_prefs WHERE sub_id = ?').bind(subB).first();
  assert.equal(gonePref, null);

  // After 10 idle days (no farm alerts, only enabled event_prefs): subA is KEPT!
  const now = Date.now();
  const pruned10 = await pruneSubscriptions(env, now + 10 * DAY);
  assert.equal(pruned10, 0);
  const stillThere = await proxy.env.DB.prepare('SELECT id FROM subscriptions WHERE id = ?').bind(subA).first();
  assert.ok(stillThere);

  // After 41 idle days (> 40-day max TTL): subA IS pruned along with its event_prefs
  const pruned41 = await pruneSubscriptions(env, now + 41 * DAY);
  assert.equal(pruned41, 1);
  const prefAfter41 = await proxy.env.DB.prepare('SELECT * FROM event_prefs WHERE sub_id = ?').bind(subA).first();
  assert.equal(prefAfter41, null);
});

test('validateEventPrefs covers helper edge cases', () => {
  assert.ok(validateEventPrefs({ enabled: 'yes', server: 'na', events: ['gr'], leads: [15] }).error);
  assert.ok(validateEventPrefs({ enabled: true, server: 'na', events: ['gr'], leads: [] }).error);
  assert.deepEqual(
    validateEventPrefs({ enabled: true, server: 'ru', events: ['gr', 'gr'], leads: [15, 15] }).value,
    { enabled: true, server: 'ru', events: ['gr'], leads: [15], oneTime: [] },
  );
  // dueEventAlerts returns empty for empty inputs
  assert.deepEqual(dueEventAlerts('na', [], [15], 0, 1000), []);
});

test('Golden Plains Battle NA weekday vs weekend slots and US Eastern DST', () => {
  const gp = CORE_EVENTS.find((e) => e.id === 'golden_plains');
  assert.equal(gp.name, 'Golden Plains Battle (Halcyona War)');

  assert.deepEqual(
    occurrencesInWindow('golden_plains', 'na', Date.UTC(2026, 11, 26, 5, 0), Date.UTC(2026, 11, 27, 4, 59)),
    [Date.UTC(2026, 11, 26, 13, 0), Date.UTC(2026, 11, 26, 17, 30), Date.UTC(2026, 11, 27, 3, 30)],
  );
  assert.deepEqual(
    occurrencesInWindow('golden_plains', 'na', Date.UTC(2026, 11, 27, 5, 0), Date.UTC(2026, 11, 28, 4, 59)),
    [Date.UTC(2026, 11, 27, 13, 0), Date.UTC(2026, 11, 27, 17, 30), Date.UTC(2026, 11, 28, 3, 30)],
  );
  assert.deepEqual(
    occurrencesInWindow('golden_plains', 'na', Date.UTC(2026, 11, 28, 5, 0), Date.UTC(2026, 11, 29, 4, 59)),
    [Date.UTC(2026, 11, 28, 13, 0), Date.UTC(2026, 11, 28, 19, 0), Date.UTC(2026, 11, 29, 3, 0)],
  );
  assert.deepEqual(
    occurrencesInWindow('golden_plains', 'na', Date.UTC(2027, 0, 1, 5, 0), Date.UTC(2027, 0, 2, 4, 59)),
    [Date.UTC(2027, 0, 1, 13, 0), Date.UTC(2027, 0, 1, 19, 0), Date.UTC(2027, 0, 2, 3, 0)],
  );
  assert.deepEqual(
    occurrencesInWindow('golden_plains', 'na', Date.UTC(2026, 6, 4, 4, 0), Date.UTC(2026, 6, 5, 3, 59)),
    [Date.UTC(2026, 6, 4, 12, 0), Date.UTC(2026, 6, 4, 16, 30), Date.UTC(2026, 6, 5, 2, 30)],
  );

  const ok = validateEventPrefs({ enabled: true, server: 'na', events: ['golden_plains'], leads: [15] });
  assert.equal(ok.error, undefined);
  assert.deepEqual(ok.value.events, ['golden_plains']);
});

test('Golden Plains Battle EU (RU) daily slots in Moscow time', () => {
  assert.deepEqual(
    occurrencesInWindow('golden_plains', 'ru', Date.UTC(2026, 11, 26, 21, 0), Date.UTC(2026, 11, 27, 20, 59)),
    [Date.UTC(2026, 11, 26, 22, 30), Date.UTC(2026, 11, 27, 8, 0), Date.UTC(2026, 11, 27, 17, 30)],
  );
  assert.deepEqual(
    occurrencesInWindow('golden_plains', 'ru', Date.UTC(2026, 11, 26, 17, 0), Date.UTC(2026, 11, 26, 18, 0)),
    [Date.UTC(2026, 11, 26, 17, 30)],
  );
  assert.deepEqual(
    occurrencesInWindow('golden_plains', 'ru', Date.UTC(2026, 11, 29, 21, 0), Date.UTC(2026, 11, 30, 20, 59)),
    [Date.UTC(2026, 11, 29, 22, 30), Date.UTC(2026, 11, 30, 8, 0), Date.UTC(2026, 11, 30, 17, 30)],
  );
  const ok = validateEventPrefs({ enabled: true, server: 'ru', events: ['golden_plains'], leads: [10] });
  assert.equal(ok.error, undefined);
});

test('lead 0 is accepted alone or with other leads and fires at the exact start', async () => {
  const alone = validateEventPrefs({ enabled: true, server: 'na', events: ['kraken'], leads: [0] });
  assert.equal(alone.error, undefined);
  assert.deepEqual(alone.value.leads, [0]);
  const both = validateEventPrefs({ enabled: true, server: 'na', events: ['kraken'], leads: [15, 0, 0] });
  assert.equal(both.error, undefined);
  assert.deepEqual(both.value.leads, [0, 15]);
  assert.ok(validateEventPrefs({ enabled: true, server: 'na', events: ['kraken'], leads: [1] }).error);

  // Sat Dec 26, 2026 NA Kraken is 23:30 UTC. Lead 0 is due at 23:30, not before.
  const start = Date.UTC(2026, 11, 26, 23, 30, 0);
  const before = dueEventAlerts('na', ['kraken'], [0], start - 60_000, start - 1);
  assert.equal(before.length, 0);
  const atStart = dueEventAlerts('na', ['kraken'], [0], start - 1000, start + 1000);
  assert.equal(atStart.length, 1);
  assert.equal(atStart[0].lead, 0);
  assert.equal(atStart[0].fireAt, start);
  assert.equal(atStart[0].occurrenceUtc, start);

  assert.equal(eventAlertTitle('Kraken', 0), 'Kraken is live now!');
  assert.equal(eventAlertTitle('Kraken', 15), 'Kraken starts in 15 minutes');
  assert.equal(eventAlertTitle('Kraken', 0).includes('0 min'), false);
});

test('sendDueEvents sends lead 0 at the occurrence start and dedupes lead 0 separately', async () => {
  const subId = await subscribe('live0');
  let r = await post('/event-prefs', {
    subscriptionId: subId,
    enabled: true,
    server: 'na',
    events: ['kraken'],
    leads: [0],
  });
  assert.equal(r.status, 200);
  assert.deepEqual(r.body.leads, [0]);

  const start = Date.UTC(2026, 11, 26, 23, 30, 0);
  const early = await sendDueEvents(env, start - 15 * 60_000, 'cron');
  assert.equal(early.due, 0);
  assert.equal(pushes.length, 0);

  const s1 = await sendDueEvents(env, start, 'cron');
  assert.equal(s1.due, 1);
  assert.equal(s1.sent, 1);
  assert.equal(pushes.length, 1);

  const row = await env.DB.prepare('SELECT lead, occurrence_utc FROM event_sent WHERE sub_id = ?').bind(subId).first();
  assert.equal(row.lead, 0);
  assert.equal(row.occurrence_utc, start);

  const s2 = await sendDueEvents(env, start + 60_000, 'cron');
  assert.equal(s2.due, 0);
  assert.equal(s2.sent, 0);
  assert.equal(pushes.length, 1);
});

test('event alert copy states the configured minutes, and lead 0 stays live now', () => {
  for (const lead of [60, 30, 15, 10, 5]) {
    assert.equal(eventAlertTitle('Kraken', lead), `Kraken starts in ${lead} minutes`);
    assert.equal(eventAlertBody('Kraken', lead, 'NA'), `Kraken is about to start in ${lead} minutes (NA)`);
    assert.equal(eventAlertTitle('Kraken', lead).includes('1h'), false);
    assert.equal(/\bmin\b/.test(eventAlertTitle('Kraken', lead)), false);
  }
  assert.equal(eventAlertTitle('Kraken', 1), 'Kraken starts in 1 minute');
  assert.equal(eventAlertBody('Kraken', 1, 'EU (RU)'), 'Kraken is about to start in 1 minute (EU (RU))');
  assert.equal(eventAlertTitle('Kraken', 0), 'Kraken is live now!');
  assert.equal(eventAlertBody('Kraken', 0, 'NA'), 'Kraken is starting now (NA)');
  assert.equal(eventAlertBody('Golden Plains Battle (Halcyona War)', 60, 'EU (RU)'), 'Golden Plains Battle (Halcyona War) is about to start in 60 minutes (EU (RU))');
  assert.equal(eventAlertTitle('Kraken', 60).includes('1h'), false);
});

function schedulerHarness(extraEnv = {}) {
  let alarm = null;
  const storage = {
    getAlarm: async () => alarm,
    setAlarm: async (t) => { alarm = t; },
    deleteAlarm: async () => { alarm = null; },
    get: async () => undefined,
    put: async () => {},
  };
  const sched = new AlertScheduler({ storage }, { ...env, ...extraEnv });
  return { sched, getAlarm: () => alarm };
}

function schedulerBinding(calls) {
  return {
    idFromName: () => 'global',
    get: () => ({
      fetch: async (url) => {
        calls.push(String(url));
        return new Response('ok');
      },
    }),
  };
}

test('nextEventAlertMs finds IG 4h, weekly, multi-lead, and DST-boundary alerts', () => {
  // NA Crimson Rift Ynystere anchors at 00:20 server time, every 4h.
  const after = Date.UTC(2026, 11, 26, 0, 0, 0);
  const ig = nextEventAlertMs('na', ['cr_ynystere'], [0], after);
  assert.ok(ig > after);
  const occs = occurrencesInWindow('cr_ynystere', 'na', after, after + 8 * 86400000);
  assert.equal(ig, occs.find((t) => t > after));

  // Lead 15 fires 15 minutes before the occurrence.
  const lead15 = nextEventAlertMs('na', ['cr_ynystere'], [15], after);
  assert.equal(lead15, ig - 15 * 60000);

  // Multi-lead picks the earliest future fireAt.
  const multi = nextEventAlertMs('na', ['cr_ynystere'], [0, 15, 60], after);
  const candidates = [];
  for (const occ of occs) {
    for (const lead of [0, 15, 60]) {
      const fireAt = occ - lead * 60000;
      if (fireAt > after) candidates.push(fireAt);
    }
  }
  assert.equal(multi, Math.min(...candidates));

  // Strictly greater: a fireAt equal to afterMs is skipped.
  const exact = nextEventAlertMs('na', ['cr_ynystere'], [0], ig);
  assert.ok(exact > ig);

  // Weekly Kraken NA: next after a known Saturday start.
  const krakenStart = Date.UTC(2026, 11, 26, 23, 30);
  const weekly = nextEventAlertMs('na', ['kraken'], [60], krakenStart - 60 * 60000 - 1);
  assert.equal(weekly, krakenStart - 60 * 60000);
  const nextWeek = nextEventAlertMs('na', ['kraken'], [0], krakenStart);
  assert.ok(nextWeek > krakenStart);
  assert.ok(nextWeek - krakenStart <= 8 * 86400000);

  // DST spring forward 2027-03-14: next NA rift after 2027-03-13 12:00 UTC stays on the server clock.
  const beforeDst = Date.UTC(2027, 2, 13, 12, 0);
  const dstNext = nextEventAlertMs('na', ['gr'], [0], beforeDst);
  assert.ok(dstNext > beforeDst);
  const dstOccs = occurrencesInWindow('gr', 'na', beforeDst, beforeDst + 8 * 86400000);
  assert.equal(dstNext, dstOccs.find((t) => t > beforeDst));

  assert.equal(nextEventAlertMs('na', [], [15], after), null);
  assert.equal(nextEventAlertMs('na', ['kraken'], [], after), null);
});

test('scheduler arms eventFireAt - 15000 with no farm timers and advances after firing', async () => {
  const subId = await subscribe('alarm-event');
  const r = await post('/event-prefs', {
    subscriptionId: subId,
    enabled: true,
    server: 'na',
    events: ['kraken'],
    leads: [15],
  });
  assert.equal(r.status, 200);

  const { sched, getAlarm } = schedulerHarness();
  const before = Date.now();
  await sched.arm();
  const fireAt = nextEventAlertMs('na', ['kraken'], [15], before + 15000);
  assert.ok(fireAt != null);
  assert.equal(getAlarm(), fireAt - 15000);

  const realNow = Date.now;
  try {
    Date.now = () => fireAt;
    const stats = await sched.run('alarm');
    assert.equal(stats.eventSent, 1);
    const next = nextEventAlertMs('na', ['kraken'], [15], fireAt + 15000);
    assert.ok(next > fireAt);
    assert.equal(getAlarm(), next - 15000);
    assert.notEqual(getAlarm(), fireAt - 15000);
    // A second arm at the same instant must not fall back onto the sent alert.
    await sched.arm();
    assert.equal(getAlarm(), next - 15000);
  } finally {
    Date.now = realNow;
  }
});

test('POST /event-prefs rearms the scheduler with the earliest upcoming event fireAt', async () => {
  const subId = await subscribe('rearm-event');
  const calls = [];
  const prev = env.SCHEDULER;
  env.SCHEDULER = schedulerBinding(calls);
  try {
    const before = Date.now();
    const r = await post('/event-prefs', {
      subscriptionId: subId,
      enabled: true,
      server: 'na',
      events: ['kraken', 'cr_ynystere'],
      leads: [5, 15],
    });
    assert.equal(r.status, 200);
    const earliest = nextEventAlertMs('na', ['kraken', 'cr_ynystere'], [5, 15], before);
    assert.equal(calls.length, 1);
    const url = new URL(calls[0]);
    assert.equal(url.pathname, '/rearm');
    assert.equal(Number(url.searchParams.get('earliest')), earliest);
    assert.equal(Number(url.searchParams.get('early')), 15000);
  } finally {
    if (prev === undefined) delete env.SCHEDULER;
    else env.SCHEDULER = prev;
  }
});

test('failed event send arms a 30s retry even with no farm timers', async () => {
  const subId = await subscribe('fail-event');
  await proxy.env.DB.prepare('UPDATE subscriptions SET endpoint = ? WHERE id = ?')
    .bind('http://127.0.0.1:9/fail', subId).run();
  const r = await post('/event-prefs', {
    subscriptionId: subId,
    enabled: true,
    server: 'na',
    events: ['kraken'],
    leads: [0],
  });
  assert.equal(r.status, 200);

  const start = nextEventAlertMs('na', ['kraken'], [0], Date.now());
  assert.ok(start != null);
  const { sched, getAlarm } = schedulerHarness();
  const realNow = Date.now;
  try {
    Date.now = () => start;
    const t0 = Date.now();
    const stats = await sched.run('alarm');
    assert.equal(stats.eventFailed, 1);
    const alarm = getAlarm();
    assert.ok(alarm != null);
    assert.ok(Math.abs(alarm - (t0 + 30000)) < 2000, 'retry alarm ' + alarm + ' vs ' + (t0 + 30000));
    const next = nextEventAlertMs('na', ['kraken'], [0], start + 15000);
    if (next != null) assert.ok(alarm < next - 15000);
  } finally {
    Date.now = realNow;
  }
});

test('Grimghast Rift starts at :20 on NA and EU (RU)', () => {
  assert.equal(CORE_EVENTS.find((e) => e.id === 'gr').na.anchorMinute, 20);
  assert.equal(CORE_EVENTS.find((e) => e.id === 'gr').ru.anchorMinute, 20);
  const na = occurrencesInWindow('gr', 'na', Date.UTC(2026, 11, 26, 8, 0), Date.UTC(2026, 11, 26, 12, 0));
  assert.ok(na.includes(Date.UTC(2026, 11, 26, 11, 20)));
  assert.equal(na.includes(Date.UTC(2026, 11, 26, 11, 21)), false);
});

test('farm timers still wake 2s early while event alerts wake 15s early', async () => {
  const subId = await subscribe('farm-vs-event');
  const farmAt = Date.now() + 3600_000;
  await proxy.env.DB.prepare('INSERT INTO alerts (sub_id, id, fire_at, title) VALUES (?, ?, ?, ?)')
    .bind(subId, 'farm1', farmAt, 'farm').run();
  const { sched, getAlarm } = schedulerHarness();
  await sched.arm();
  assert.equal(getAlarm(), farmAt - 2000);

  await proxy.env.DB.prepare('DELETE FROM alerts').run();
  const r = await post('/event-prefs', {
    subscriptionId: subId, enabled: true, server: 'na', events: ['kraken'], leads: [15],
  });
  assert.equal(r.status, 200);
  const before = Date.now();
  await sched.arm();
  const fireAt = nextEventAlertMs('na', ['kraken'], [15], before + 15000);
  assert.equal(getAlarm(), fireAt - 15000);
});

test('sendDueEvents writes delivery timing rows', async () => {
  await proxy.env.DB.prepare('DELETE FROM deliveries').run();
  const subId = await subscribe('delivery-event');
  const r = await post('/event-prefs', {
    subscriptionId: subId, enabled: true, server: 'na', events: ['kraken'], leads: [0],
  });
  assert.equal(r.status, 200);
  const start = Date.UTC(2026, 11, 26, 23, 30, 0);
  const stats = await sendDueEvents(env, start, 'alarm');
  assert.equal(stats.sent, 1);
  const row = await proxy.env.DB.prepare(
    'SELECT alert_id, fire_at, sent_at, status, push_ms, via FROM deliveries WHERE sub_id = ?'
  ).bind(subId).first();
  assert.equal(row.alert_id, 'evt:kraken:0');
  assert.equal(row.fire_at, start);
  assert.equal(row.status, 201);
  assert.equal(row.via, 'alarm');
  assert.ok(row.push_ms >= 0);
  assert.ok(row.sent_at >= start);
  const sent = await proxy.env.DB.prepare('SELECT sent_at FROM event_sent WHERE sub_id = ?').bind(subId).first();
  assert.equal(sent.sent_at, row.sent_at);
});

test('Daily Reset is 00:00 server time for NA and EU (RU), including DST', () => {
  const ev = CORE_EVENTS.find((e) => e.id === 'daily_reset');
  assert.equal(ev.name, 'Daily Reset');
  assert.equal(ev.category, 'daily');
  assert.equal(serverWallToUtcMs('na', 2026, 12, 28, 0, 0), Date.UTC(2026, 11, 28, 5, 0)); // 00:00 EST
  assert.equal(serverWallToUtcMs('ru', 2026, 12, 28, 0, 0), Date.UTC(2026, 11, 27, 21, 0)); // 00:00 MSK
  assert.equal(serverWallToUtcMs('na', 2026, 7, 4, 0, 0), Date.UTC(2026, 6, 4, 4, 0)); // 00:00 EDT
  assert.equal(serverWallToUtcMs('ru', 2026, 7, 4, 0, 0), Date.UTC(2026, 6, 3, 21, 0));
  assert.deepEqual(
    occurrencesInWindow('daily_reset', 'na', Date.UTC(2026, 11, 28, 0, 0), Date.UTC(2026, 11, 29, 0, 0)),
    [Date.UTC(2026, 11, 28, 5, 0)],
  );
  assert.deepEqual(
    occurrencesInWindow('daily_reset', 'ru', Date.UTC(2026, 11, 27, 12, 0), Date.UTC(2026, 11, 28, 12, 0)),
    [Date.UTC(2026, 11, 27, 21, 0)],
  );
});

test('POST /event-prefs accepts optional oneTime and defaults omitted oneTime to repeating', async () => {
  const subId = await subscribe('onetime-validate');
  let r = await post('/event-prefs', {
    subscriptionId: subId, enabled: true, server: 'na', events: ['daily_reset'], leads: [15, 0],
  });
  assert.equal(r.status, 200);
  assert.deepEqual(r.body.oneTime, []);
  let row = await proxy.env.DB.prepare('SELECT one_time FROM event_prefs WHERE sub_id = ?').bind(subId).first();
  assert.equal(row.one_time, '{}');

  r = await post('/event-prefs', {
    subscriptionId: subId, enabled: true, server: 'na', events: ['daily_reset', 'kraken'], leads: [15, 0], oneTime: ['daily_reset'],
  });
  assert.equal(r.status, 200);
  assert.deepEqual(r.body.oneTime, ['daily_reset']);
  row = await proxy.env.DB.prepare('SELECT one_time FROM event_prefs WHERE sub_id = ?').bind(subId).first();
  const stored = JSON.parse(row.one_time);
  assert.equal(typeof stored.daily_reset, 'number');

  r = await post('/event-prefs', {
    subscriptionId: subId, enabled: true, server: 'na', events: ['kraken'], leads: [15], oneTime: ['nope'],
  });
  assert.equal(r.status, 400);

  // Older client omitting oneTime clears one-time back to repeating.
  r = await post('/event-prefs', {
    subscriptionId: subId, enabled: true, server: 'na', events: ['daily_reset'], leads: [15],
  });
  assert.equal(r.status, 200);
  assert.deepEqual(r.body.oneTime, []);
});

test('one-time multi-lead fires earlier leads, then disables after the final lead', async () => {
  const subId = await subscribe('onetime-fire');
  const occ = Date.UTC(2026, 11, 28, 5, 0); // NA Daily Reset
  const savedAt = occ - 2 * 3600_000;
  assert.equal(oneTimeTargetMs('daily_reset', 'na', savedAt, [15, 5, 0]), occ);

  // Save time is wall clock of the worker route, so write the target directly.
  const r = await post('/event-prefs', {
    subscriptionId: subId,
    enabled: true,
    server: 'na',
    events: ['daily_reset', 'kraken'],
    leads: [15, 5, 0],
    oneTime: ['daily_reset'],
  });
  assert.equal(r.status, 200);
  await proxy.env.DB.prepare('UPDATE event_prefs SET one_time = ? WHERE sub_id = ?')
    .bind(JSON.stringify({ daily_reset: occ }), subId).run();

  const early = await sendDueEvents(env, occ - 15 * 60_000, 'cron');
  assert.equal(early.sent, 1);
  let row = await proxy.env.DB.prepare('SELECT enabled, events, one_time FROM event_prefs WHERE sub_id = ?').bind(subId).first();
  assert.equal(Number(row.enabled), 1);
  assert.deepEqual(JSON.parse(row.events).sort(), ['daily_reset', 'kraken']);
  assert.ok(JSON.parse(row.one_time).daily_reset === occ);

  const mid = await sendDueEvents(env, occ - 5 * 60_000, 'cron');
  assert.equal(mid.sent, 1);
  row = await proxy.env.DB.prepare('SELECT enabled, events, one_time FROM event_prefs WHERE sub_id = ?').bind(subId).first();
  assert.deepEqual(JSON.parse(row.events).sort(), ['daily_reset', 'kraken']);

  const fin = await sendDueEvents(env, occ, 'cron');
  assert.equal(fin.sent, 1);
  row = await proxy.env.DB.prepare('SELECT enabled, events, one_time FROM event_prefs WHERE sub_id = ?').bind(subId).first();
  assert.equal(Number(row.enabled), 1);
  assert.deepEqual(JSON.parse(row.events), ['kraken']);
  assert.deepEqual(JSON.parse(row.one_time), {});

  const nextDay = await sendDueEvents(env, occ + 24 * 3600_000, 'cron');
  assert.equal(nextDay.sent, 0);
  row = await proxy.env.DB.prepare('SELECT events FROM event_prefs WHERE sub_id = ?').bind(subId).first();
  assert.deepEqual(JSON.parse(row.events), ['kraken']);
});

test('one-time last event sets enabled = 0 after its final lead', async () => {
  const subId = await subscribe('onetime-last');
  const occ = Date.UTC(2026, 11, 28, 5, 0);
  const r = await post('/event-prefs', {
    subscriptionId: subId,
    enabled: true,
    server: 'na',
    events: ['daily_reset'],
    leads: [0],
    oneTime: ['daily_reset'],
  });
  assert.equal(r.status, 200);
  await proxy.env.DB.prepare('UPDATE event_prefs SET one_time = ? WHERE sub_id = ?')
    .bind(JSON.stringify({ daily_reset: occ }), subId).run();
  const fin = await sendDueEvents(env, occ, 'cron');
  assert.equal(fin.sent, 1);
  const row = await proxy.env.DB.prepare('SELECT enabled, events, one_time FROM event_prefs WHERE sub_id = ?').bind(subId).first();
  assert.equal(Number(row.enabled), 0);
  assert.deepEqual(JSON.parse(row.events), []);
  assert.deepEqual(JSON.parse(row.one_time), {});
});
