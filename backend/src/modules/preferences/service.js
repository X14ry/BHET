'use strict';

/**
 * Discovery preferences. A user without a saved row gets defaults:
 * their own intention (or ANY before they choose one), ages 18-99,
 * distance anywhere, everyone.
 */
const ApiError = require('../../utils/ApiError');
const { PREFERENCE_AGE_MIN, PREFERENCE_AGE_MAX } = require('../meta/constants');
const profilesRepo = require('../profiles/repo');
const repo = require('./repo');

function toDto(row) {
  return {
    intentionFilter: row.intention_filter,
    ageMin: row.age_min,
    ageMax: row.age_max,
    maxDistanceKm: row.max_distance_km,
    showGender: row.show_gender,
  };
}

async function defaultsFor(userId) {
  const profile = await profilesRepo.findProfile(userId);
  return {
    intentionFilter: profile?.intention ?? 'ANY',
    ageMin: PREFERENCE_AGE_MIN,
    ageMax: PREFERENCE_AGE_MAX,
    maxDistanceKm: null,
    showGender: null,
  };
}

/** `isDefault` tells the app whether the user has saved preferences yet. */
async function getPreferences(userId) {
  const row = await repo.findByUserId(userId);
  if (row) return { ...toDto(row), isDefault: false };
  return { ...(await defaultsFor(userId)), isDefault: true };
}

async function updatePreferences(userId, changes) {
  const { isDefault: _isDefault, ...current } = await getPreferences(userId);
  const merged = { ...current, ...changes };
  if (merged.ageMin > merged.ageMax) {
    throw ApiError.unprocessable('Some fields are invalid', 'VALIDATION_ERROR', [
      { path: 'ageMax', message: 'ageMax must be greater than or equal to ageMin' },
    ]);
  }
  await repo.upsert(userId, merged);
  return getPreferences(userId);
}

module.exports = { getPreferences, updatePreferences };
