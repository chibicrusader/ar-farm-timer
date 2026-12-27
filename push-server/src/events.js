// Deterministic ArcheRage v1 In-Game Events & World Bosses schedules.
// Shared math with the Flutter client (lib/services/event_schedule.dart):
//   - NA server time: America/New_York (US Eastern, DST-aware)
//   - EU (RU) server time: Europe/Moscow (UTC+3 year-round)
//   - 4-hour in-game clock events (CR/GR) and fixed weekly server-time slots.

export const EVENT_SCHEDULE_VERSION = 1;
export const VALID_SERVERS = Object.freeze(['na', 'ru']);
export const VALID_LEADS = Object.freeze([0, 5, 10, 15, 30, 60]);

// Weekday numbers match ISO / Dart DateTime.weekday: 1=Mon .. 7=Sun.
const ALL_DAYS = Object.freeze([1, 2, 3, 4, 5, 6, 7]);

export const CORE_EVENTS = Object.freeze([
  Object.freeze({
    id: 'daily_reset',
    name: 'Daily Reset',
    category: 'daily',
    categoryLabel: 'Daily',
    durationMin: 1,
    kind: 'weekly',
    na: Object.freeze([
      Object.freeze({ days: ALL_DAYS, hour: 0, minute: 0 }),
    ]),
    ru: Object.freeze([
      Object.freeze({ days: ALL_DAYS, hour: 0, minute: 0 }),
    ]),
  }),
  // Rifts (4-hour in-game clock)
  Object.freeze({
    id: 'cr_ynystere',
    name: 'Crimson Rift (Ynystere / Cinderstone)',
    category: 'rifts',
    categoryLabel: 'Rift',
    durationMin: 60,
    kind: 'ig4h',
    na: Object.freeze({ anchorHour: 0, anchorMinute: 20 }),
    ru: Object.freeze({ anchorHour: 0, anchorMinute: 20 }),
  }),
  Object.freeze({
    id: 'cr_auroria',
    name: 'Crimson Rift (Auroria)',
    category: 'rifts',
    categoryLabel: 'Rift',
    durationMin: 60,
    kind: 'ig4h',
    na: Object.freeze({ anchorHour: 1, anchorMinute: 20 }),
    ru: Object.freeze({ anchorHour: 1, anchorMinute: 20 }),
  }),
  Object.freeze({
    id: 'gr',
    name: 'Grimghast Rift',
    category: 'rifts',
    categoryLabel: 'Rift',
    durationMin: 60,
    kind: 'ig4h',
    na: Object.freeze({ anchorHour: 2, anchorMinute: 20 }),
    ru: Object.freeze({ anchorHour: 2, anchorMinute: 20 }),
  }),

  // Sea & PvP Events
  Object.freeze({
    id: 'abyssal',
    name: 'Abyssal Attack',
    category: 'sea_pvp',
    categoryLabel: 'Sea & PvP',
    durationMin: 61,
    kind: 'weekly',
    na: Object.freeze([
      { days: [2, 4, 6], hour: 15, minute: 59 },
      { days: [2, 4, 6], hour: 20, minute: 29 },
    ]),
    ru: Object.freeze([
      { days: [2, 4, 6], hour: 11, minute: 59 },
      { days: [2, 4, 6], hour: 21, minute: 29 },
    ]),
  }),
  Object.freeze({
    id: 'lusca',
    name: 'Lusca Awakening',
    category: 'sea_pvp',
    categoryLabel: 'Sea & PvP',
    durationMin: 60,
    kind: 'weekly',
    na: Object.freeze([
      { days: ALL_DAYS, hour: 16, minute: 30 },
      { days: ALL_DAYS, hour: 21, minute: 0 },
    ]),
    ru: Object.freeze([
      { days: ALL_DAYS, hour: 12, minute: 30 },
      { days: ALL_DAYS, hour: 22, minute: 0 },
    ]),
  }),
  Object.freeze({
    id: 'golden_plains',
    name: 'Golden Plains Battle (Halcyona War)',
    category: 'sea_pvp',
    categoryLabel: 'Sea & PvP',
    durationMin: 60,
    kind: 'weekly',
    na: Object.freeze([
      { days: ALL_DAYS, hour: 8, minute: 0 },
      { days: [1, 2, 3, 4, 5], hour: 14, minute: 0 },
      { days: [1, 2, 3, 4, 5], hour: 22, minute: 0 },
      { days: [6, 7], hour: 12, minute: 30 },
      { days: [6, 7], hour: 22, minute: 30 },
    ]),
    ru: Object.freeze([
      { days: ALL_DAYS, hour: 1, minute: 30 },
      { days: ALL_DAYS, hour: 11, minute: 0 },
      { days: ALL_DAYS, hour: 20, minute: 30 },
    ]),
  }),

  // World Bosses
  Object.freeze({
    id: 'kraken',
    name: 'Kraken',
    category: 'bosses',
    categoryLabel: 'World Boss',
    durationMin: 120,
    kind: 'weekly',
    na: Object.freeze([
      { days: [7], hour: 10, minute: 30 },
      { days: [2, 6], hour: 18, minute: 30 },
    ]),
    ru: Object.freeze([
      { days: [2, 4], hour: 22, minute: 30 },
      { days: [6], hour: 19, minute: 30 },
    ]),
  }),
  Object.freeze({
    id: 'black_dragon',
    name: 'Black Dragon',
    category: 'bosses',
    categoryLabel: 'World Boss',
    durationMin: 120,
    kind: 'weekly',
    na: Object.freeze([
      { days: [7], hour: 9, minute: 0 },
      { days: [2], hour: 20, minute: 0 },
      { days: [6], hour: 17, minute: 0 },
    ]),
    ru: Object.freeze([
      { days: [2, 4], hour: 21, minute: 30 },
      { days: [6], hour: 18, minute: 30 },
    ]),
  }),
  Object.freeze({
    id: 'leviathan',
    name: 'Leviathan',
    category: 'bosses',
    categoryLabel: 'World Boss',
    durationMin: 600,
    kind: 'weekly',
    na: Object.freeze([
      { days: [1, 3, 5], hour: 20, minute: 5 },
    ]),
    ru: Object.freeze([
      { days: [2, 4], hour: 20, minute: 5 },
      { days: [6], hour: 17, minute: 5 },
    ]),
  }),
  Object.freeze({
    id: 'charybdis',
    name: 'Charybdis',
    category: 'bosses',
    categoryLabel: 'World Boss',
    durationMin: 120,
    kind: 'weekly',
    na: Object.freeze([
      { days: [4, 7], hour: 21, minute: 30 },
    ]),
    ru: Object.freeze([
      { days: [4, 7], hour: 21, minute: 30 },
    ]),
  }),
  Object.freeze({
    id: 'red_dragon',
    name: "Red Dragon's Keep",
    category: 'bosses',
    categoryLabel: 'World Boss',
    durationMin: 60,
    kind: 'weekly',
    na: Object.freeze([
      { days: [1, 3, 5, 7], hour: 7, minute: 30 },
      { days: [1, 3, 5, 7], hour: 11, minute: 0 },
      { days: [1, 3, 5, 7], hour: 20, minute: 0 },
    ]),
    ru: Object.freeze([
      { days: [1, 3, 5, 7], hour: 2, minute: 0 },
      { days: [1, 3, 5, 7], hour: 10, minute: 30 },
      { days: [1, 3, 5, 7], hour: 20, minute: 0 },
    ]),
  }),
]);

export const CORE_EVENTS_BY_ID = new Map(CORE_EVENTS.map((e) => [e.id, e]));
const VALID_LEAD_SET = new Set(VALID_LEADS);

/** ISO weekday 1=Mon .. 7=Sun for a UTC calendar date. */
function isoWeekday(year, month, day) {
  const dow = new Date(Date.UTC(year, month - 1, day)).getUTCDay(); // 0=Sun..6=Sat
  return dow === 0 ? 7 : dow;
}

/** Nth Sunday of a month (1-indexed), returning the day-of-month. */
function nthSunday(year, month, nth) {
  const firstDow = new Date(Date.UTC(year, month - 1, 1)).getUTCDay(); // 0=Sun
  const firstSun = 1 + ((7 - firstDow) % 7);
  return firstSun + (nth - 1) * 7;
}

/**
 * Converts a server wall-clock date/time to UTC epoch ms.
 * - 'na': America/New_York (EDT UTC-4 from 2nd Sun Mar 02:00 EST to 1st Sun Nov 02:00 EDT; else EST UTC-5)
 * - 'ru': Europe/Moscow (UTC+3 year-round)
 */
export function serverWallToUtcMs(server, year, month, day, hour, minute) {
  const baseUtc = Date.UTC(year, month - 1, day, hour, minute, 0, 0);
  if (server === 'ru') return baseUtc - 3 * 3600 * 1000;
  // NA: America/New_York
  const dstStartUtc = Date.UTC(year, 2, nthSunday(year, 3, 2), 7, 0, 0, 0); // 2nd Sun Mar 02:00 EST = 07:00Z
  const dstEndUtc = Date.UTC(year, 10, nthSunday(year, 11, 1), 6, 0, 0, 0); // 1st Sun Nov 02:00 EDT = 06:00Z
  const candEdt = baseUtc + 4 * 3600 * 1000;
  if (candEdt >= dstStartUtc && candEdt < dstEndUtc) return candEdt;
  return baseUtc + 5 * 3600 * 1000;
}

/**
 * Returns all occurrence UTC timestamps (ms) for [eventId] on [server]
 * that fall inside [windowStartMs, windowEndMs] (inclusive).
 */
export function occurrencesInWindow(eventId, server, windowStartMs, windowEndMs) {
  const ev = CORE_EVENTS_BY_ID.get(eventId);
  if (!ev) return [];
  const out = [];
  // Pad by 1 day on each side so timezone offsets near midnight are always covered.
  const startDay = Math.floor(windowStartMs / 86400000) - 1;
  const endDay = Math.floor(windowEndMs / 86400000) + 1;
  for (let d = startDay; d <= endDay; d++) {
    const dt = new Date(d * 86400000);
    const y = dt.getUTCFullYear();
    const m = dt.getUTCMonth() + 1;
    const day = dt.getUTCDate();
    if (ev.kind === 'ig4h') {
      const cfg = ev[server];
      for (let k = 0; k < 6; k++) {
        const utc = serverWallToUtcMs(server, y, m, day, cfg.anchorHour + k * 4, cfg.anchorMinute);
        if (utc >= windowStartMs && utc <= windowEndMs) out.push(utc);
      }
    } else {
      const wd = isoWeekday(y, m, day);
      const slots = ev[server];
      for (const s of slots) {
        if (!s.days.includes(wd)) continue;
        const utc = serverWallToUtcMs(server, y, m, day, s.hour, s.minute);
        if (utc >= windowStartMs && utc <= windowEndMs) out.push(utc);
      }
    }
  }
  out.sort((a, b) => a - b);
  return out;
}

/**
 * Returns due alert descriptors [{ event, occurrenceUtc, lead, fireAt }]
 * whose fireAt = occurrenceUtc - lead*60_000 is within [windowStartMs, windowEndMs].
 */
export function dueEventAlerts(server, eventIds, leads, windowStartMs, windowEndMs) {
  if (!eventIds.length || !leads.length) return [];
  const maxLeadMs = Math.max(...leads) * 60_000;
  const minLeadMs = Math.min(...leads) * 60_000;
  const occStart = windowStartMs + minLeadMs;
  const occEnd = windowEndMs + maxLeadMs;
  const due = [];
  for (const id of eventIds) {
    const event = CORE_EVENTS_BY_ID.get(id);
    if (!event) continue;
    const occs = occurrencesInWindow(id, server, occStart, occEnd);
    for (const occurrenceUtc of occs) {
      for (const lead of leads) {
        const fireAt = occurrenceUtc - lead * 60_000;
        if (fireAt >= windowStartMs && fireAt <= windowEndMs) {
          due.push({ event, occurrenceUtc, lead, fireAt });
        }
      }
    }
  }
  due.sort((a, b) => a.fireAt - b.fireAt);
  return due;
}


/** Earliest occurrence whose final lead (min lead) fires at or after savedAtMs. */
export function oneTimeTargetMs(eventId, server, savedAtMs, leads) {
  if (!Array.isArray(leads) || !leads.length) return null;
  const minLead = Math.min(...leads.map(Number));
  const occs = occurrencesInWindow(eventId, server, savedAtMs - 24 * 3600 * 1000, savedAtMs + 8 * 24 * 3600 * 1000);
  for (const occ of occs) {
    const finalFire = occ - minLead * 60_000;
    if (finalFire >= savedAtMs) return occ;
  }
  return null;
}

/** Parse stored one_time JSON. Array form has null targets (derive from updated_at). Object maps id -> occurrence ms. */
export function parseStoredOneTime(raw) {
  let value = raw;
  if (typeof raw === 'string') {
    try { value = JSON.parse(raw); } catch { return {}; }
  }
  const out = {};
  if (Array.isArray(value)) {
    for (const id of value) if (typeof id === 'string') out[id] = null;
    return out;
  }
  if (value && typeof value === 'object') {
    for (const [id, occ] of Object.entries(value)) {
      if (typeof occ === 'number' && Number.isFinite(occ)) out[id] = occ;
      else if (occ == null) out[id] = null;
    }
  }
  return out;
}

/** Validates and canonicalizes a POST /event-prefs payload. Throws error message string on invalid input. */
export function validateEventPrefs(body) {
  if (typeof body.enabled !== 'boolean') return { error: 'enabled must be a boolean' };
  const server = body.server;
  if (!VALID_SERVERS.includes(server)) return { error: 'server must be "na" or "ru"' };
  if (!Array.isArray(body.events)) return { error: 'events must be an array' };
  if (!Array.isArray(body.leads)) return { error: 'leads must be an array' };

  const eventsSet = new Set();
  for (const raw of body.events) {
    if (typeof raw !== 'string' || !CORE_EVENTS_BY_ID.has(raw)) {
      return { error: `unknown event id: ${String(raw).slice(0, 40)}` };
    }
    eventsSet.add(raw);
  }
  const leadsSet = new Set();
  for (const raw of body.leads) {
    if (typeof raw !== 'number' || !Number.isInteger(raw) || !VALID_LEAD_SET.has(raw)) {
      return { error: `invalid lead time: ${String(raw).slice(0, 20)}` };
    }
    leadsSet.add(raw);
  }

  const events = [...eventsSet].sort();
  const leads = [...leadsSet].sort((a, b) => a - b);

  if (body.enabled && events.length === 0) {
    return { error: 'pick at least one event before activating' };
  }
  if (body.enabled && leads.length === 0) {
    return { error: 'pick at least one lead time before activating' };
  }

  let oneTime = [];
  if (body.oneTime !== undefined && body.oneTime !== null) {
    if (!Array.isArray(body.oneTime)) return { error: 'oneTime must be an array' };
    const oneSet = new Set();
    for (const raw of body.oneTime) {
      if (typeof raw !== 'string' || !CORE_EVENTS_BY_ID.has(raw)) {
        return { error: 'unknown oneTime event id: ' + String(raw).slice(0, 40) };
      }
      if (eventsSet.has(raw)) oneSet.add(raw);
    }
    oneTime = [...oneSet].sort();
  }

  return {
    value: {
      enabled: body.enabled,
      server,
      events,
      leads,
      oneTime,
    },
  };
}

function minuteWord(lead) {
  return lead === 1 ? 'minute' : 'minutes';
}

/** Push title for an event alert. Uses the configured lead, not the clock at send time. */
export function eventAlertTitle(eventName, lead) {
  if (lead === 0) return `${eventName} is live now!`;
  return `${eventName} starts in ${lead} ${minuteWord(lead)}`;
}

/** Push body for an event alert. Lead 0 is the start itself. */
export function eventAlertBody(eventName, lead, serverLabel) {
  if (lead === 0) return `${eventName} is starting now (${serverLabel})`;
  return `${eventName} is about to start in ${lead} ${minuteWord(lead)} (${serverLabel})`;
}

/**
 * Earliest event alert fireAt = occurrenceUtc - lead*60_000 strictly after [afterMs],
 * across the selected events and leads. Searches 8 days ahead so weekly bosses
 * are found. Returns null if none.
 */
export function nextEventAlertMs(server, eventIds, leads, afterMs) {
  if (!Array.isArray(eventIds) || !Array.isArray(leads) || !eventIds.length || !leads.length) return null;
  const maxLeadMs = Math.max(...leads.map(Number)) * 60_000;
  const occEnd = afterMs + 8 * 24 * 3600 * 1000 + maxLeadMs;
  let best = null;
  for (const id of eventIds) {
    if (!CORE_EVENTS_BY_ID.has(id)) continue;
    const occs = occurrencesInWindow(id, server, afterMs, occEnd);
    for (const occurrenceUtc of occs) {
      for (const lead of leads) {
        const fireAt = occurrenceUtc - Number(lead) * 60_000;
        if (fireAt > afterMs && (best == null || fireAt < best)) best = fireAt;
      }
    }
  }
  return best;
}
