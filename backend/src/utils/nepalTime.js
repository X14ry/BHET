'use strict';

/**
 * Nepal time (UTC+05:45, no daylight saving). Activity schedules and the
 * "when I'm free" days are in Nepal time; the database stores UTC.
 */
const OFFSET_MS = (5 * 60 + 45) * 60_000;
const DAY_MS = 24 * 60 * 60_000;

function shifted(date) {
  return new Date(date.getTime() + OFFSET_MS);
}

/** "2026-12-05" for the Nepal calendar day of `date`. */
function nepalDate(date) {
  return shifted(date).toISOString().slice(0, 10);
}

/** 1 = Monday ... 7 = Sunday, in Nepal. */
function nepalWeekday(date) {
  return ((shifted(date).getUTCDay() + 6) % 7) + 1;
}

/** "16:30", the Nepal clock time of `date`. */
function nepalClock(date) {
  return shifted(date).toISOString().slice(11, 16);
}

/** MORNING (before 12:00), AFTERNOON (before 17:00) or EVENING, in Nepal. */
function partOfDay(date) {
  const hour = shifted(date).getUTCHours();
  if (hour < 12) return 'MORNING';
  if (hour < 17) return 'AFTERNOON';
  return 'EVENING';
}

/** The UTC instant of `time` ("16:30:00") on the Nepal day "YYYY-MM-DD". */
function fromNepal(day, time) {
  return new Date(Date.parse(`${day}T${time}Z`) - OFFSET_MS);
}

/** "YYYY-MM-DD" `days` after the Nepal day "YYYY-MM-DD". */
function addDays(day, days) {
  return new Date(Date.parse(`${day}T00:00:00Z`) + days * DAY_MS).toISOString().slice(0, 10);
}

module.exports = { nepalDate, nepalWeekday, nepalClock, partOfDay, fromNepal, addDays };
