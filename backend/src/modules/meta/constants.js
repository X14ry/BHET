'use strict';

/**
 * Fixed value lists shared by validation and the meta endpoints. Labels are
 * English display text; the app can translate by `code` later (e.g. Nepali).
 */

const INTENTIONS = Object.freeze(['FRIENDS', 'DATING']);

/** Stored in profiles.gender and used by the "show me" filter in discovery preferences. */
const GENDERS = Object.freeze([
  { code: 'WOMAN', label: 'Woman' },
  { code: 'MAN', label: 'Man' },
  { code: 'NON_BINARY', label: 'Non-binary' },
  { code: 'OTHER', label: 'Another gender' },
  { code: 'PREFER_NOT_TO_SAY', label: 'Prefer not to say' },
]);
const GENDER_CODES = Object.freeze(GENDERS.map((gender) => gender.code));

/** Allowed max_distance_km values (NULL = anywhere). Must match chk_prefs_distance. */
const DISTANCE_BANDS_KM = Object.freeze([5, 10, 25, 50]);

const PREFERENCE_AGE_MIN = 18;
const PREFERENCE_AGE_MAX = 99;

const INTERESTS_MIN = 3;
const INTERESTS_MAX = 10;

const PHOTOS_MAX = 4;

module.exports = {
  INTENTIONS,
  GENDERS,
  GENDER_CODES,
  DISTANCE_BANDS_KM,
  PREFERENCE_AGE_MIN,
  PREFERENCE_AGE_MAX,
  INTERESTS_MIN,
  INTERESTS_MAX,
  PHOTOS_MAX,
};
