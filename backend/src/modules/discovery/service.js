'use strict';

/**
 * GET /discovery: profile cards for the signed-in user.
 * Cards never contain email, date of birth, area id or coordinates.
 */
const ApiError = require('../../utils/ApiError');
const { ageOn } = require('../../utils/age');
const { distanceBand } = require('../../utils/geo');
const usersRepo = require('../users/repo');
const profilesRepo = require('../profiles/repo');
const { assertProfileComplete } = require('../profiles/service');
const { areaLabel, groupPhotos } = require('../profiles/publicProfile');
const preferencesService = require('../preferences/service');
const { buildWhyShown } = require('./whyShown');
const repo = require('./repo');

const invalidCursor = () =>
  ApiError.unprocessable('Invalid cursor. Start again without one.', 'INVALID_CURSOR');

function encodeCursor(row) {
  return Buffer.from(
    JSON.stringify([row.shared_count, row.activity.toISOString(), row.user_id]),
  ).toString('base64url');
}

function decodeCursor(cursor) {
  if (!cursor) return null;
  let parsed;
  try {
    parsed = JSON.parse(Buffer.from(cursor, 'base64url').toString('utf8'));
  } catch {
    throw invalidCursor();
  }
  if (!Array.isArray(parsed) || parsed.length !== 3) throw invalidCursor();
  const [shared, activityIso, id] = parsed;
  const activity = new Date(activityIso);
  const validInt = (n) => Number.isSafeInteger(n) && n >= 0;
  if (
    !validInt(shared) ||
    !validInt(id) ||
    typeof activityIso !== 'string' ||
    Number.isNaN(activity.getTime())
  ) {
    throw invalidCursor();
  }
  return { shared, activity, id };
}

async function discover(viewerId, { limit, cursor }) {
  await assertProfileComplete(viewerId);
  const page = { limit, cursor: decodeCursor(cursor) };

  const [account, profile, prefs] = await Promise.all([
    usersRepo.findById(viewerId),
    profilesRepo.findProfile(viewerId),
    preferencesService.getPreferences(viewerId),
  ]);
  const viewer = {
    id: viewerId,
    intention: profile.intention,
    gender: profile.gender,
    age: ageOn(account.date_of_birth),
    areaId: profile.area_id,
  };

  // One extra row tells us whether there is a next page.
  const rows = await repo.findCandidates(viewer, prefs, { ...page, limit: limit + 1 });
  const hasMore = rows.length > limit;
  const pageRows = rows.slice(0, limit);

  const ids = pageRows.map((row) => row.user_id);
  const [shared, photoRows] = await Promise.all([
    repo.sharedInterests(viewerId, ids),
    repo.photosOf(ids),
  ]);
  const photos = groupPhotos(photoRows);

  const cards = pageRows.map((row) => {
    const sharedInterests = shared.get(row.user_id);
    return {
      userId: row.user_id,
      displayName: row.display_name,
      age: row.age,
      intention: row.intention,
      areaLabel: areaLabel(row),
      distanceBand: distanceBand(row.distance_km),
      photos: photos.get(row.user_id) || [],
      bio: row.bio,
      sharedInterests,
      whyShown: buildWhyShown({
        viewer: { intention: viewer.intention, city: profile.area_city },
        filter: prefs.intentionFilter,
        candidate: { intention: row.intention, city: row.area_city },
        shared: sharedInterests.map((interest) => interest.name),
      }),
    };
  });

  return {
    cards,
    nextCursor: hasMore ? encodeCursor(pageRows.at(-1)) : null,
  };
}

module.exports = { discover, encodeCursor, decodeCursor };
