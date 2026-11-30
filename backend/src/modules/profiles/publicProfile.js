'use strict';

/**
 * How a user appears to OTHER users (discovery cards, connections).
 * Never includes email, date of birth, area id or any coordinates.
 */
const { publicUrl } = require('../../services/storage');

/**
 * Coarse area label. With show_area on: "Jawalakhel, Lalitpur". With it off,
 * only the city: "Lalitpur".
 */
function areaLabel({ show_area: showArea, area_name: areaName, area_city: city }) {
  if (!city) return null;
  return showArea ? `${areaName}, ${city}` : city;
}

function toPublicPhoto(row) {
  return { id: row.id, url: publicUrl(row.url), position: row.position };
}

/** Groups photo rows ({ user_id, id, url, position }) by user id. */
function groupPhotos(rows) {
  const byUser = new Map();
  for (const row of rows) {
    if (!byUser.has(row.user_id)) byUser.set(row.user_id, []);
    byUser.get(row.user_id).push(toPublicPhoto(row));
  }
  return byUser;
}

module.exports = { areaLabel, toPublicPhoto, groupPhotos };
