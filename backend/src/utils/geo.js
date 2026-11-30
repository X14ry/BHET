'use strict';

/**
 * Distance helpers. Distances are always between AREA CENTROIDS (the seeded
 * neighbourhood centre points), never between people, and other users only
 * ever see the coarse band label, never a number of kilometres.
 */
const { DISTANCE_BANDS_KM } = require('../modules/meta/constants');

const EARTH_RADIUS_KM = 6371;
const toRadians = (degrees) => (degrees * Math.PI) / 180;

/** Great-circle (Haversine) distance in km. Mirrors the SQL in discovery/repo.js. */
function haversineKm(lat1, lon1, lat2, lon2) {
  const dLat = toRadians(lat2 - lat1);
  const dLon = toRadians(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRadians(lat1)) * Math.cos(toRadians(lat2)) * Math.sin(dLon / 2) ** 2;
  return 2 * EARTH_RADIUS_KM * Math.asin(Math.min(1, Math.sqrt(a)));
}

/** "Within 5 km" ... "Within 50 km", or "More than 50 km away". */
function distanceBand(km) {
  const band = DISTANCE_BANDS_KM.find((limit) => km <= limit);
  return band ? `Within ${band} km` : `More than ${DISTANCE_BANDS_KM.at(-1)} km away`;
}

/**
 * SQL for the Haversine distance between two areas tables aliased `from` and
 * `to`. Aliases are fixed identifiers from code, never user input.
 */
function haversineSql(from, to) {
  return `(${2 * EARTH_RADIUS_KM} * ASIN(LEAST(1, SQRT(
    POWER(SIN(RADIANS(${to}.latitude - ${from}.latitude) / 2), 2) +
    COS(RADIANS(${from}.latitude)) * COS(RADIANS(${to}.latitude)) *
    POWER(SIN(RADIANS(${to}.longitude - ${from}.longitude) / 2), 2)
  ))))`;
}

module.exports = { EARTH_RADIUS_KM, haversineKm, distanceBand, haversineSql };
