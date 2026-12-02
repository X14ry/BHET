'use strict';

/**
 * Turns weekly schedules into dated sessions. A session can be booked until
 * one hour before it starts, up to 28 days ahead.
 */
const { nepalDate, fromNepal, addDays } = require('../../utils/nepalTime');

const SESSION_DAYS = 28;
const BOOKING_CUTOFF_MS = 60 * 60_000;

/** `schedules` = [{ weekday, start_time }]; returns sorted Dates. */
function upcomingSessions(schedules, now = new Date()) {
  const today = nepalDate(now);
  const starts = [];
  for (let i = 0; i <= SESSION_DAYS; i += 1) {
    const day = addDays(today, i);
    const weekday = ((new Date(`${day}T00:00:00Z`).getUTCDay() + 6) % 7) + 1;
    for (const s of schedules) {
      if (s.weekday !== weekday) continue;
      const at = fromNepal(day, s.start_time);
      if (at.getTime() - now.getTime() >= BOOKING_CUTOFF_MS) starts.push(at);
    }
  }
  return starts.sort((a, b) => a - b);
}

module.exports = { SESSION_DAYS, BOOKING_CUTOFF_MS, upcomingSessions };
