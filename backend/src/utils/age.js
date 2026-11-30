'use strict';

/**
 * Age helpers. Dates of birth are calendar dates ("YYYY-MM-DD") with no time
 * zone. "Today" is taken in UTC, so a birthday starts at 00:00 UTC.
 */

const MIN_AGE = 18;
const MAX_AGE = 120;

function parseIsoDate(value) {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value);
  if (!match) throw new TypeError(`Expected a YYYY-MM-DD date, got "${value}"`);
  return { year: Number(match[1]), month: Number(match[2]), day: Number(match[3]) };
}

/** Whole years between `dateOfBirth` (YYYY-MM-DD) and `today` (a Date, read in UTC). */
function ageOn(dateOfBirth, today = new Date()) {
  const { year, month, day } = parseIsoDate(dateOfBirth);
  const ty = today.getUTCFullYear();
  const tm = today.getUTCMonth() + 1;
  const td = today.getUTCDate();
  let age = ty - year;
  if (tm < month || (tm === month && td < day)) age -= 1;
  return age;
}

/** True when the date is not after `today` (UTC). YYYY-MM-DD strings sort chronologically. */
function isNotInFuture(dateOfBirth, today = new Date()) {
  parseIsoDate(dateOfBirth);
  return dateOfBirth <= today.toISOString().slice(0, 10);
}

function isAdult(dateOfBirth, today = new Date()) {
  return ageOn(dateOfBirth, today) >= MIN_AGE;
}

module.exports = { MIN_AGE, MAX_AGE, ageOn, isNotInFuture, isAdult };
