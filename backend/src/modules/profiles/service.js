'use strict';

/**
 * The signed-in user's own profile ("/me"): account, profile fields,
 * interests, photos and profile completeness.
 *
 * Completeness rule (single source of truth: `missingFields`):
 *   displayName, gender, intention, area and 3-10 interests are required.
 *   Bio and photos are optional. Only complete profiles appear in discovery.
 */
const { withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const { publicUrl } = require('../../services/storage');
const usersRepo = require('../users/repo');
const { toAccountDto } = require('../users/service');
const metaRepo = require('../meta/repo');
const { INTERESTS_MIN, INTERESTS_MAX } = require('../meta/constants');
const repo = require('./repo');

/** Field names in the order the stepped setup asks for them. */
function missingFields(profile, interestCount) {
  const missing = [];
  if (!profile?.display_name) missing.push('displayName');
  if (!profile?.gender) missing.push('gender');
  if (!profile?.intention) missing.push('intention');
  if (interestCount < INTERESTS_MIN || interestCount > INTERESTS_MAX) missing.push('interests');
  if (!profile?.area_id) missing.push('area');
  return missing;
}

/** Recomputes and stores profiles.profile_complete. Call inside the write transaction. */
async function refreshCompleteness(userId, db) {
  const profile = await repo.findProfile(userId, db);
  const interests = await repo.listUserInterests(userId, db);
  await repo.setProfileComplete(userId, missingFields(profile, interests.length).length === 0, db);
}

function toProfileDto(row) {
  if (!row) {
    return {
      displayName: null,
      gender: null,
      bio: null,
      intention: null,
      area: null,
      showArea: true,
    };
  }
  return {
    displayName: row.display_name,
    gender: row.gender,
    bio: row.bio,
    intention: row.intention,
    area: row.area_id ? { id: row.area_id, name: row.area_name, city: row.area_city } : null,
    showArea: Boolean(row.show_area),
  };
}

function toPhotoDto(row) {
  return { id: row.id, url: publicUrl(row.url), position: row.position };
}

async function getMe(userId) {
  const user = await usersRepo.findById(userId);
  if (!user) throw ApiError.unauthorized('Account not found');
  const [profile, interests, photos] = await Promise.all([
    repo.findProfile(userId),
    repo.listUserInterests(userId),
    repo.listPhotos(userId),
  ]);
  const missing = missingFields(profile, interests.length);
  return {
    account: toAccountDto(user),
    profile: toProfileDto(profile),
    interests,
    photos: photos.map(toPhotoDto),
    profileComplete: missing.length === 0,
    missing,
  };
}

async function updateProfile(userId, fields) {
  if (fields.areaId !== undefined && !(await metaRepo.findAreaById(fields.areaId))) {
    throw ApiError.unprocessable('Choose an area from the list', 'UNKNOWN_AREA', [
      { path: 'areaId', message: 'Unknown area' },
    ]);
  }
  await withTransaction(async (db) => {
    await repo.lockUser(userId, db);
    await repo.ensureProfile(userId, db);
    await repo.updateProfileFields(userId, fields, db);
    await refreshCompleteness(userId, db);
  });
  return getMe(userId);
}

async function setInterests(userId, interestIds) {
  const existing = new Set(await metaRepo.findExistingInterestIds(interestIds));
  const unknown = interestIds.filter((id) => !existing.has(id));
  if (unknown.length > 0) {
    throw ApiError.unprocessable('Some interests do not exist', 'UNKNOWN_INTEREST', [
      { path: 'interestIds', message: `Unknown interest id(s): ${unknown.join(', ')}` },
    ]);
  }
  await withTransaction(async (db) => {
    await repo.lockUser(userId, db);
    await repo.ensureProfile(userId, db);
    await repo.replaceUserInterests(userId, interestIds, db);
    await refreshCompleteness(userId, db);
  });
  return getMe(userId);
}

/** Discovery and liking need a finished profile (others must be able to see who you are). */
async function assertProfileComplete(userId, db) {
  const profile = await repo.findProfile(userId, db);
  if (!profile || !profile.profile_complete) {
    throw ApiError.conflict(
      'Finish your profile (name, gender, intention, area and 3 interests) first',
      'PROFILE_INCOMPLETE',
    );
  }
  return profile;
}

module.exports = {
  missingFields,
  toPhotoDto,
  getMe,
  updateProfile,
  setInterests,
  assertProfileComplete,
};
