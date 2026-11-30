'use strict';

/**
 * Plain-text summary of an ACCEPTED meetup that the user sends to a trusted
 * contact through the phone's share sheet. Contains only the venue (a public
 * place), the time, and the partner's display name. No coordinates, no
 * tracking link, no account details.
 */

const CATEGORY_LABEL = {
  CAFE: 'cafe',
  PARK: 'park',
  RESTAURANT: 'restaurant',
  MUSEUM: 'museum',
  LIBRARY: 'library',
  MALL: 'shopping mall',
  OTHER: 'public place',
};

function formatWhen(date, timeZone) {
  return new Intl.DateTimeFormat('en-GB', {
    timeZone,
    weekday: 'long',
    day: 'numeric',
    month: 'long',
    year: 'numeric',
    hour: 'numeric',
    minute: '2-digit',
    hour12: true,
    timeZoneName: 'short',
  }).format(date);
}

/**
 * @param sharerName  the user sharing (their display name)
 * @param partnerName the person they are meeting
 * @param venue       { name, category, areaName, city }
 */
function buildShareText({ sharerName, partnerName, venue, scheduledAt, note, timeZone }) {
  // Some venue names already include their area ("Himalayan Java Coffee, Thamel").
  const place = venue.name.includes(venue.areaName)
    ? `${venue.name}, ${venue.city}`
    : `${venue.name}, ${venue.areaName}, ${venue.city}`;
  const lines = [
    'BHET meetup plan (shared for safety)',
    `Meeting: ${partnerName}, someone I met on BHET`,
    `Where: ${place} (public ${CATEGORY_LABEL[venue.category]})`,
    `When: ${formatWhen(new Date(scheduledAt), timeZone)}`,
  ];
  if (note) lines.push(`Note: ${note}`);
  lines.push(`Shared by ${sharerName}. BHET never shares live location.`);
  return lines.join('\n');
}

module.exports = { buildShareText, formatWhen };
