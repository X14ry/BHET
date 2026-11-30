'use strict';

const repo = require('./repo');
const { GENDERS } = require('./constants');

async function interests() {
  return repo.listInterests();
}

async function areas() {
  return repo.listAreas();
}

async function reportReasons() {
  return repo.listReportReasons();
}

async function randomIcebreakers(count) {
  return repo.randomIcebreakers(count);
}

function genders() {
  return GENDERS;
}

module.exports = { interests, areas, reportReasons, randomIcebreakers, genders };
