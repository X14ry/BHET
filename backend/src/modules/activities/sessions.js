'use strict';

/**
 * Turns weekly schedules into dated sessions. A session can be booked until
 * one hour before it starts, up to 28 days ahead.
 */
const { nepalDate, fromNepal, addDays } = require('../../utils/nepalTime');

const SESSION_DAYS = 28;
const BOOKING_CUTOFF_MS = 60 * 60_000;

/** Sessions with `from <= start < to`; `schedules` = [{ weekday, start_time "HH:MM:SS" }]. */
function sessionsBetween(schedules, from, to) {
  const starts = [];
  for (let day = nepalDate(from); fromNepal(day, '00:00:00') < to; day = addDays(day, 1)) {
    const weekday = ((new Date(`${day}T00:00:00Z`).getUTCDay() + 6) % 7) + 1;
    for (const s of schedules) {
      if (s.weekday !== weekday) continue;
      const at = fromNepal(day, s.start_time);
      if (at >= from && at < to) starts.push(at);
    }
  }
  return starts.sort((a, b) => a - b);
}

/** The end of the booking window (exclusive): midnight after the 28th day ahead, Nepal time. */
function bookingWindowEnd(now = new Date()) {
  return fromNepal(addDays(nepalDate(now), SESSION_DAYS + 1), '00:00:00');
}

/** The bookable sessions: from one hour from now to the end of the 28th day ahead. */
function upcomingSessions(schedules, now = new Date()) {
  return sessionsBetween(
    schedules,
    new Date(now.getTime() + BOOKING_CUTOFF_MS),
    bookingWindowEnd(now),
  );
}

/** Is `startsAt` one of the weekly times? */
function onSchedule(schedules, startsAt) {
  return sessionsBetween(schedules, startsAt, new Date(startsAt.getTime() + 1)).length > 0;
}

module.exports = {
  SESSION_DAYS,
  BOOKING_CUTOFF_MS,
  sessionsBetween,
  upcomingSessions,
  bookingWindowEnd,
  onSchedule,
};
