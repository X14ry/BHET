'use strict';

/**
 * Seeded public venues. Meetups can only be planned at one of these, never at
 * a free-text address, so nobody has to share where they live.
 */
const repo = require('./repo');

function toVenueDto(row) {
  return {
    id: row.id,
    name: row.name,
    category: row.category,
    publicNote: row.public_note,
    area: { id: row.area_id, name: row.area_name, city: row.area_city },
  };
}

async function listVenues(filters) {
  return (await repo.listActive(filters)).map(toVenueDto);
}

module.exports = { toVenueDto, listVenues };
